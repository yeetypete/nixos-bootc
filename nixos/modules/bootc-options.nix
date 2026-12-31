{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.boot.bootc;
  common = import ./common.nix { inherit pkgs; };
in
{
  options.boot.bootc = {
    enable = lib.mkEnableOption "booting from a sealed bootc image";

    package = lib.mkOption {
      type = lib.types.package;
      # Use the image's systemd, so that bootctl finds the signed systemd-boot.
      default = pkgs.callPackage ../../pkgs/bootc/package.nix {
        systemd = config.systemd.package;
        withPre615 = lib.versionOlder config.boot.kernelPackages.kernel.version "6.15";
        withPre612 = lib.versionOlder config.boot.kernelPackages.kernel.version "6.12";
      };
      defaultText = lib.literalMD "bootc, built with `config.systemd.package`";
      description = "The bootc package used at runtime, in the system and its initrd.";
    };

    buildPackage = lib.mkOption {
      type = lib.types.package;
      default =
        if pkgs.stdenv.buildPlatform.canExecute pkgs.stdenv.hostPlatform then
          cfg.package
        else
          pkgs.buildPackages.callPackage ../../pkgs/bootc/package.nix { };
      defaultText = lib.literalMD "`boot.bootc.package` when executable on the build platform, otherwise bootc for the build platform";
      description = "The bootc package used at build time to compute the image's composefs digest.";
    };

    secureBoot = {
      enable = lib.mkEnableOption "Secure Boot signing of the UKI and systemd-boot";

      certificate = lib.mkOption {
        type = lib.types.path;
        description = "The db certificate the signatures are verified against.";
      };

      enrollKeys = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = "A directory of PK, KEK and db .auth files for systemd-boot to enroll.";
      };

      signatures = {
        uki = lib.mkOption {
          type = lib.types.path;
          description = ''
            Offline signature of `config.system.build.bootcSignedData.uki`,
            e.g. from `openssl dgst -sha256 -sign <key>`.
            See {manpage}`systemd-sbsign(8)`.
          '';
        };

        systemd-boot = lib.mkOption {
          type = lib.types.path;
          description = ''
            Offline signature of `config.system.build.bootcSignedData.systemd-boot`.
            It is part of the image's composefs digest, so sign this before the UKI.
          '';
        };
      };
    };

    luks.enable = lib.mkEnableOption ''
      unlocking a LUKS-encrypted root partition in the initrd.
      systemd-gpt-auto-generator opens it as /dev/mapper/root'';

    install.settings = lib.mkOption {
      inherit (common.settingsFormat) type;
      default = { };
      description = ''
        Configuration for `bootc install`, shipped in the image. Only read when
        bootc runs from the image. See {manpage}`bootc-install-config(5)`.
      '';
    };

    setupRoot.settings = lib.mkOption {
      inherit (common.settingsFormat) type;
      default = { };
      description = ''
        Configuration for `bootc-root-setup.service`.
        See {manpage}`bootc-setup-root-conf(5)`.
      '';
    };
  };
}
