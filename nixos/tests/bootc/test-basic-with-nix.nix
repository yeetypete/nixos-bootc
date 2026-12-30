# Install the system's sealed image with bootc, boot the disk, then switch to
# an update and roll back.
{
  lib,
  nodes,
  ...
}:
let
  scripts = import ./scripts.nix;
in
{
  imports = [ ./node-installer.nix ];

  name = "bootc-with-nix";

  nodes.machine = {
    imports = [ ./node-machine.nix ];
    # Share the update image from the host.
    virtualisation.sharedDirectories.update = {
      source = "${nodes.update.system.build.bootcImage}";
      target = "/run/update";
    };

    nix = {
      daemon.enable = false;
      enable = true;
    };
  };
  # A second version of the system. Its image is used to test `bootc switch`.
  # It is never booted.
  nodes.update = {
    imports = [ ./node-machine.nix ];
    system.image.version = lib.mkForce "2";
  };

  testScript =
    # Python
    ''
      ${scripts.installAndBoot nodes.machine}

      ${scripts.subtests nodes.machine}

      with subtest("Nix store works and verifies"):
        machine.succeed("nix-store --verify")
    '';
}
