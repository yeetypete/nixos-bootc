# Install the system's sealed image with bootc, boot the disk, then switch to
# an update and roll back.
{
  nodes,
  ...
}:
let
  scripts = import ./scripts.nix;
in
{
  imports = [ ./node-installer.nix ];

  name = "nix";

  nodes.machine = {
    imports = [ ./node-machine.nix ];

    nix = {
      daemon.enable = false;
      enable = true;
    };
  };

  testScript =
    # Python
    ''
      ${scripts.installAndBoot nodes.machine}

      ${scripts.subtests nodes.machine}

      with subtest("Nix store works and verifies"):
        machine.succeed("nix-store --check-validity $(readlink -f /run/current-system)")
    '';
}
