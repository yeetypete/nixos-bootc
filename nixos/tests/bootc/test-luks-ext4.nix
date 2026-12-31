# Format the disk with disko, with a LUKS-encrypted root partition, install
# the sealed image with `bootc install to-filesystem`, and boot it. The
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

  name = "bootc-luks";

  nodes.machine =
    { ... }:
    {
      imports = [
        inputs.disko.nixosModules.disko
        ./node-machine.nix
        ../../../examples/luks-ext4.nix
      ];

      disko.devices.disk.main = {
        # The disk in the installer.
        device = "/dev/vdb";
        content.partitions.root.content = {
          # Faster key derivation for the test.
          extraFormatArgs = [ "--iter-time=1" ];
        };
      };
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

      machine.succeed("mount /dev/vda1 /boot")

      ${testLib.scripts.subtests nodes.machine}
    '';
}
