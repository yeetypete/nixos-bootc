# Boot the machine from the LUKS test and open a root shell in it.
{
  lib,
  hostPkgs,
  nodes,
  ...
}:
let
  scripts = import ./scripts.nix;
in
{
  imports = [ ./test-luks.nix ];

  name = lib.mkForce "bootc-shell-luks";

  sshBackdoor.enable = true;

  testScript =
    lib.mkForce
      # Python
      ''
        ${scripts.installAndBootEncrypted nodes.machine}

        ${scripts.sshShell { inherit lib hostPkgs; }}
      '';
}
