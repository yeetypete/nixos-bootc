# Disk layout with a LUKS-encrypted root partition, for
# `bootc install to-filesystem`. Requires disko's NixOS module.
{ lib, pkgs, ... }:
{
  boot.bootc.luks.enable = true;

  # Only use disko to partition, format and mount the disk at /mnt before
  # installing. At boot, systemd-gpt-auto-generator finds the partitions and
  # bootc-root-setup.service mounts the root.
  disko.enableConfig = false;

  disko.devices.disk.main = {
    type = "disk";
    # The disk on the install host.
    device = lib.mkDefault "/dev/nvme0n1";
    content = {
      type = "gpt";
      partitions = {
        # bootc finds the ESP on the disk of the root filesystem and mounts it
        # itself.
        ESP = {
          type = "EF00";
          size = "1G";
          content = {
            type = "filesystem";
            format = "vfat";
          };
        };
        root = {
          # The root partition type from the Discoverable Partitions
          # Specification, which `root=gpt-auto` looks for.
          type =
            {
              x86_64-linux = "4f68bce3-e8cd-4db1-96e7-fbcaf984b709";
              aarch64-linux = "b921b045-1df0-41c3-af44-4c6f280d3fae";
            }
            .${pkgs.stdenv.hostPlatform.system};

          size = "100%";
          content = {
            type = "luks";
            # systemd-gpt-auto-generator opens the partition with this name.
            name = "root";
            # disko reads the passphrase from this file. Create it before you
            # run disko, and delete it after the install.
            passwordFile = lib.mkDefault "/tmp/luks-passphrase";
            content = {
              type = "filesystem";
              format = "ext4";
              # The composefs repository needs fs-verity.
              extraArgs = [
                "-O"
                "verity"
              ];
              mountpoint = "/";
            };
          };
        };
      };
    };
  };
}
