let
  imageArgs = machineConfig: ''
    " --source-imgref oci:${machineConfig.system.build.bootcImage}:latest"
    " --target-imgref localhost/nixos:latest"
    " --composefs-backend --bootloader systemd --generic-image"
  '';

  # The passphrase of the encrypted root partition in the LUKS tests.
  luksPassphrase = "supersecret";

  # Install the sealed image with `bootc install to-disk`, which partitions
  # the disk itself.
  installToDisk =
    machineConfig:
    # Python
    ''
      installer.succeed(
        "bootc install to-disk"
        ${imageArgs machineConfig}
        " --filesystem ext4 /dev/vdb >&2",
      )
    '';

  # Partition, format and mount the disk at /mnt with the machine's disko
  # layout, then install the sealed image with `bootc install to-filesystem`.
  installToFilesystem =
    machineConfig:
    # Python
    ''
      installer.succeed("${machineConfig.system.build.diskoScript} --yes-wipe-all-disks >&2")

      installer.succeed(
        "bootc install to-filesystem"
        ${imageArgs machineConfig}
        " /mnt >&2",
      )
      installer.succeed("umount -R /mnt")
    '';

  # Install the machine's sealed image on the installer's disk, and boot it.
  # `install` is the Python code that installs the image on /dev/vdb.
  # `passphrase` unlocks an encrypted root partition at every boot.
  installAndBoot =
    {
      install,
      passphrase ? null,
    }:
    # Python
    ''
      import os

      passphrase = ${if passphrase == null then "None" else builtins.toJSON passphrase}

      def boot_machine():
        # With Secure Boot, systemd-boot enrolls the keys and reboots.
        machine.start(allow_reboot=True)
        if passphrase is not None:
          machine.wait_for_console_text("Please enter passphrase for disk")
          machine.send_console(f"{passphrase}\n")
        machine.wait_for_unit("multi-user.target")
        log.info("Machine booted.")

      installer.start()
      installer.wait_for_unit("multi-user.target")
      ${install}
      installer.shutdown()
      os.environ["NIX_DISK_IMAGE"] = str(installer.state_dir / "empty0.qcow2")

      boot_machine()
    '';

  # Install the sealed image with `installToFilesystem` on a disk with an
  # encrypted root partition, and boot it. The machine's disko layout reads
  # the passphrase from the file in its `passwordFile`.
  installAndBootEncrypted =
    machineConfig:
    installAndBoot {
      passphrase = luksPassphrase;
      install =
        # Python
        ''
          log.info("Write passphrase file for Disko install.")
          installer.succeed("printf %s ${luksPassphrase} > ${machineConfig.disko.devices.disk.main.content.partitions.root.content.passwordFile}")

          ${installToFilesystem machineConfig}
        '';
    };

  # Open a root shell in the machine through the SSH backdoor of the test
  # driver. The test must set `sshBackdoor.enable = true`.
  sshShell =
    { lib, hostPkgs }:
    # Python
    ''
      import subprocess

      serial_stdout_off()

      subprocess.run([
        "${lib.getExe hostPkgs.openssh_gssapi}", f"vsock-mux/{machine.vsock_host}",
        "-o", "User=root",
        "-F", "${hostPkgs.systemd}/lib/systemd/ssh_config.d/20-systemd-ssh-proxy.conf",
      ])
    '';

  subtests =
    machineConfig:
    # Python
    ''
      import json
      from pathlib import Path
      from typing import Any

      def bootc_booted() -> dict[str, Any]:
        return json.loads(machine.succeed("bootc status --format json"))["status"]["booted"]

      with subtest("The system is running"):
        _, state = machine.execute("systemctl is-system-running --wait")
        t.assertEqual(state.strip(), "running", machine.succeed("systemctl --failed --no-legend"))

      with subtest("Root is a transient overlay of the composefs image"):
        digest = Path("${machineConfig.system.build.composefsDigest}").read_text().strip()
        t.assertIn(f"composefs.digest=v1-sha512-12:{digest}", machine.succeed("cat /proc/cmdline"))
        t.assertEqual(
          machine.succeed("findmnt --noheadings --output FSTYPE,SOURCE /").split(),
          ["overlay", f"transient:composefs={digest}"],
        )

      with subtest("bootc booted the UKI it installed"):
        booted = bootc_booted()
        t.assertEqual(booted["composefs"]["bootType"].lower(), "uki")
        t.assertEqual(booted["composefs"]["verity"], digest)
        machine.succeed(f"test -e /boot/EFI/Linux/bootc/bootc_composefs-{digest}.efi")

      with subtest("The deployed image is labelled with its version"):
        t.assertEqual(bootc_booted()["image"]["version"], "${machineConfig.system.image.version}")

      with subtest("The physical root with the repository is read-only at /sysroot"):
        machine.succeed("test -d /sysroot/composefs/images")
        t.assertIn("ro", machine.succeed("findmnt --noheadings --output OPTIONS /sysroot").strip().split(","))
        machine.fail("rm -rf /sysroot/state")
        machine.succeed("test -d /sysroot/state/deploy")

      with subtest("/var is persistent, the rest of the root is transient"):
        t.assertIn("/state/os/default/var", machine.succeed("findmnt --noheadings --output SOURCE /var"))
        machine.succeed("touch /var/persistent /etc/transient")
        machine.shutdown()
        boot_machine()
        machine.succeed("test -e /var/persistent")
        machine.fail("test -e /etc/transient")
    '';
in
{
  inherit
    installAndBoot
    installAndBootEncrypted
    installToDisk
    installToFilesystem
    sshShell
    subtests
    ;
}
