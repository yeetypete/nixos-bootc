# Boot the machine from the Secure Boot test and open a root shell in it.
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
  imports = [ ./test-secure-boot.nix ];

  name = lib.mkForce "bootc-shell-normal";

  sshBackdoor.enable = true;

  testScript =
    lib.mkForce
      # Python
      ''
        ${scripts.installAndBoot { install = scripts.installToDisk nodes.machine; }}

        ${scripts.sshShell { inherit lib hostPkgs; }}
      '';
}
