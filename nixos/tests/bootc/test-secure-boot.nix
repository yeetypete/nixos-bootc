# Boot the sealed image with Secure Boot enforced. Secure Boot keys
# are enrolled by systemd-boot on first boot.
{
  nodes,
  hostPkgs,
  ...
}:
let
  scripts = import ./scripts.nix;

  keys = hostPkgs.callPackage ./secure-boot-keys.nix { };

  # Placeholder for an external signer.
  sign =
    config: name:
    hostPkgs.runCommand "${name}.sig" { nativeBuildInputs = [ hostPkgs.openssl ]; } ''
      openssl dgst -sha256 -sign ${keys}/db.key -out $out \
        ${config.system.build.bootcSignedData.${name}}
    '';
in
{
  imports = [ ./node-installer.nix ];

  name = "bootc-secure-boot";

  nodes.machine =
    { config, ... }:
    {
      imports = [ ./node-machine.nix ];

      boot.bootc.secureBoot = {
        enable = true;
        certificate = "${keys}/db.pem";
        enrollKeys = "${keys}/auto";
        signatures = {
          uki = sign config "uki";
          systemd-boot = sign config "systemd-boot";
        };
      };
    };

  testScript =
    # Python
    ''
      ${scripts.installAndBoot { install = scripts.installToDisk nodes.machine; }}

      with subtest("The system booted with Secure Boot enabled"):
        t.assertIn("Secure Boot: enabled (user)", machine.succeed("bootctl status"))

      ${scripts.subtests nodes.machine}
    '';
}
