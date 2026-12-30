# Boot the sealed image with Secure Boot enforced. Secure Boot keys
# are enrolled by systemd-boot on first boot.
{
  config,
  nodes,
  hostPkgs,
  testLib,
  ...
}:
let
  # Throwaway Secure Boot keys for tests, made with `generate-secure-boot-keys`.
  keys = ./secure-boot-keys;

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
      ${testLib.scripts.installAndBoot { install = testLib.scripts.installToDisk nodes.machine; }}

      ${config.breakpointHook}

      with subtest("The system booted with Secure Boot enabled"):
        t.assertIn("Secure Boot: enabled (user)", machine.succeed("bootctl status"))

      ${testLib.scripts.subtests nodes.machine}
    '';
}
