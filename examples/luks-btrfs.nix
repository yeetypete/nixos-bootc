# Disk layout with a LUKS-encrypted btrfs root partition, for
# `bootc install to-filesystem`. Requires disko's NixOS module.
{ lib, pkgs, ... }:
{
  boot.bootc.luks.enable = true;
  # Adds btrfs to the initrd.
  boot.bootc.install.settings.install.filesystem.root.type = "btrfs";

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
            # btrfs supports fs-verity, which the composefs repository needs,
            # without a format option.
            content = {
              type = "btrfs";
              extraArgs = [ "-f" ];
              subvolumes = {
                "/root".mountpoint = "/";
                "/home".mountpoint = "/home";
                "/persist".mountpoint = "/persist";
                "/swap" = {
                  mountpoint = "/swap";
                  swap.swapfile.size = lib.mkDefault "512M";
                };
              };
            };
          };
        };
      };
    };
  };

  # systemd-gpt-auto-generator mounts the default subvolume (the top level)
  # at /sysroot, unless `rootflags=` selects an other one.
  boot.kernelParams = [ "rootflags=subvol=/root" ];

  # With `disko.enableConfig = false`, disko does not add these mounts.
  fileSystems =
    lib.genAttrs
      [
        "/home"
        "/persist"
        "/swap"
      ]
      (mountpoint: {
        device = "/dev/mapper/root";
        fsType = "btrfs";
        options = [ "subvol=${mountpoint}" ];
      });

  swapDevices = [ { device = "/swap/swapfile"; } ];
}
