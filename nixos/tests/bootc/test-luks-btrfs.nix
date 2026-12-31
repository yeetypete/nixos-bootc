# Format the disk with disko, with a LUKS-encrypted btrfs root partition,
# install the sealed image with `bootc install to-filesystem`, and boot it. The
# passphrase is typed on the serial console at every boot.
{
  config,
  nodes,
  testLib,
  inputs,
  ...
}:
{
  imports = [ ./node-installer.nix ];

  name = "bootc-luks-btrfs";

  nodes.machine =
    { lib, ... }:
    {
      imports = [
        inputs.disko.nixosModules.disko
        ./node-machine.nix
        ../../../examples/luks-btrfs.nix
      ];

      disko.devices.disk.main = {
        device = "/dev/vdb";

        content.partitions.root.content = {
          # Faster key derivation for the test.
          extraFormatArgs = [ "--iter-time=1" ];
        };
      };

      # The VM module sets `swapDevices` to `[]` with the same priority. Lists
      # with the same priority are concatenated.
      swapDevices = lib.mkVMOverride [ { device = "/swap/swapfile"; } ];
    };

  testScript =
    # Python
    ''
      ${testLib.scripts.installAndBootEncrypted nodes.machine}

      ${config.breakpointHook}

      with subtest("The root partition is encrypted"):
        t.assertTrue("crypt" in
          machine.succeed("lsblk --noheadings --output TYPE /dev/mapper/root").split(),
        )
        t.assertIn("/dev/mapper/root", machine.succeed("findmnt --noheadings --output SOURCE /sysroot"))

      with subtest("The physical root is the btrfs subvolume /root"):
        t.assertEqual(
          machine.succeed("findmnt --noheadings --output FSTYPE,FSROOT /sysroot").split(),
          ["btrfs", "/root"],
        )

      with subtest("The subvolumes are mounted"):
        for mountpoint in ["/home", "/persist", "/swap"]:
          t.assertEqual(
            machine.succeed(f"findmnt --noheadings --output FSTYPE,FSROOT {mountpoint}").split(),
            ["btrfs", mountpoint],
          )

      with subtest("The swap file is active"):
        t.assertIn("/swap/swapfile", machine.succeed("swapon --show=NAME --noheadings").split())

      machine.succeed("mount /dev/vda1 /boot")

      # Reboots the machine.
      ${testLib.scripts.subtests nodes.machine}

      with subtest("/home and /persist are persistent"):
        machine.succeed("touch /home/persistent /persist/persistent")
        machine.shutdown()
        boot_machine()
        machine.succeed("test -e /home/persistent")
        machine.succeed("test -e /persist/persistent")
    '';
}
