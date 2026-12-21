# Format the disk with disko, with a LUKS-encrypted root partition, install
# the sealed image with `bootc install to-filesystem`, and boot it. The
# passphrase is typed on the serial console at every boot.
{
  nodes,
  ...
}:
let
  scripts = import ./scripts.nix;
in
{
  imports = [ ./node-installer.nix ];

  name = "bootc-luks";

  nodes.machine =
    { diskoModule, ... }:
    {
      imports = [
        diskoModule
        ./node-machine.nix
        ../../../examples/luks-ext4.nix
      ];

      disko.devices.disk.main = {
        # The disk in the installer.
        device = "/dev/vdb";
        content.partitions.root.content = {
          passwordFile = "/run/luks-passphrase";
          # Faster key derivation for the test.
          extraFormatArgs = [ "--iter-time=1" ];
        };
      };
    };

  testScript =
    # Python
    ''
      ${scripts.installAndBootEncrypted nodes.machine}

      with subtest("The root partition is encrypted"):
        t.assertTrue("crypt" in
          machine.succeed("lsblk --noheadings --output TYPE /dev/mapper/root").split(),
        )
        t.assertIn("/dev/mapper/root", machine.succeed("findmnt --noheadings --output SOURCE /sysroot"))

      machine.succeed("mount /dev/vda1 /boot")

      ${scripts.subtests nodes.machine}
    '';
}
