# nixos-bootc

Boot NixOS from sealed [bootc](https://github.com/bootc-dev/bootc) images.

nixos-bootc builds your NixOS system into a sealed bootc image, which bootc
installs, updates and boots with its
[composefs backend](https://bootc.dev/bootc/bootc-composefs.html).
Combined with
[fs-verity](https://www.kernel.org/doc/html/latest/filesystems/fsverity.html)
and a digest embedded in the UKI, this provides cryptographic verification of
the entire filesystem tree.

Advantages over
[`image.repart.verityStore`](https://github.com/NixOS/nixpkgs/blob/master/nixos/modules/image/repart-verity-store.nix)
([dm-verity](https://docs.kernel.org/admin-guide/device-mapper/verity.html)):

- No fixed partition layout: image sizes and the number of images kept can
  be changed after partitioning, limited only by free disk space.
- Deduplication: files with identical content across images share a single
  copy on disk and in the page cache.
- Installs, updates and rollback are handled by bootc.
- NixOS systems are represented as OCI images. Existing tooling and
  infrastructure for container images, such as registries, signing and
  transports, can all be leveraged.

> [!WARNING]
> This NixOS module is experimental and is still a work in progress.

## How it works

At build time, the module:

1. Builds the system's closure as a bootc image.
2. Computes the image's digest.
3. Builds a UKI whose kernel command line holds the digest.
4. Seals the image by adding the UKI to `/boot`, optionally signed for Secure
   Boot. The result is `system.build.bootcImage`, an OCI image layout.

`bootc install` then deploys the image to a disk. At boot, systemd-boot starts
the UKI. In the initrd, `bootc-root-setup.service` mounts the image matching
the UKI's digest as the root filesystem, overlaid with a tmpfs. The physical
root is mounted read-only at `/sysroot`. This is where bootc adds new images,
and where `/var` preserves application state across boots and updates.

```txt
ESP
└── EFI/
    ├── BOOT/BOOTX64.EFI           systemd-boot
    └── Linux/bootc/bootc_composefs-<digest>.efi  UKI, with composefs.digest= in kernel command line
root partition (e.g. ext4 with fs-verity enabled)  mounted at /sysroot
├── composefs/                     the images and their files
└── state/
    ├── deploy/<digest>/           per-image state: /etc (unused by default), var -> ../../os/default/var
    └── os/default/var/            /var, shared by all images
```

## Requirements

The install host (which runs `bootc install`):

- Nix with flakes enabled.
- `/etc/containers/policy.json`, e.g. from `virtualisation.containers.enable`.

The target device:

- UEFI firmware.
- A root filesystem that supports fs-verity, e.g. ext4 made with
  `mkfs.ext4 -O verity`.
- A root partition with the type from the
  [Discoverable Partitions Specification](https://uapi-group.org/specifications/specs/discoverable_partitions_specification/).
  The initrd finds it with `root=gpt-auto`.

The `bootc install to-disk` command sets up the partitions and filesystems to
meet these requirements.

## Usage

```nix
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  inputs.nixos-bootc.url = "github:yeetypete/nixos-bootc";
  inputs.nixos-bootc.inputs.nixpkgs.follows = "nixpkgs";

  outputs =
    { nixpkgs, nixos-bootc, ... }:
    {
      nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
        modules = [
          nixos-bootc.nixosModules.default
          { boot.bootc.enable = true; }
          ./configuration.nix
        ];
      };
    };
}
```

Build the sealed image as an OCI image layout:

```sh
nix build .#nixosConfigurations.myhost.config.system.build.bootcImage
```

See [`examples/sealed-root.nix`](examples/sealed-root.nix) for a minimal
working configuration.

Install it on the disk of the target device, using the bootc installation
from the image:

```sh
sudo nix run .#nixosConfigurations.myhost.config.boot.bootc.package -- \
  install to-disk --source-imgref oci:./result:latest --composefs-backend \
  --filesystem ext4 --bootloader systemd --generic-image --wipe /dev/sdX
```

`install to-disk` partitions the disk itself. To control the partitioning,
mount the root partition, e.g. at `/mnt`, and the ESP at `/mnt/boot`. Then use
`install to-filesystem` instead:

```sh
bootc install to-filesystem --source-imgref oci:./result:latest \
  --composefs-backend --bootloader systemd --generic-image /mnt
```

The partitions and filesystems must then meet the
[requirements](#requirements) for the target device.

For later updates, push a new image to a registry and switch to it on the
installed system:

```sh
skopeo copy oci:./result:latest docker://registry.example.com/os:latest
bootc switch registry.example.com/os:latest
```

The new image is used from the next boot. `bootc status` shows the booted and
staged images, and `bootc rollback` makes the previous image the default
again.

## Configuration

- `boot.bootc.enable`: boot from a sealed bootc image.
- `boot.bootc.setupRoot.settings`: configuration for
  `bootc-root-setup.service`, such as how the root, `/etc` and `/var` are
  mounted. See
  [`bootc-setup-root-conf(5)`](https://bootc.dev/bootc/man/bootc-setup-root-conf.5.html).
- `boot.bootc.install.settings`: configuration for `bootc install`, shipped in
  the image. Only read when bootc runs from the image. See
  [`bootc-install-config(5)`](https://bootc.dev/bootc/man/bootc-install-config.5.html).
- `boot.bootc.package` and `boot.bootc.buildPackage`: the bootc packages used
  in the system and at build time.
- `boot.bootc.secureBoot`: see [Secure Boot](#secure-boot).

## Secure Boot

`boot.bootc.secureBoot` signs the UKI and systemd-boot for Secure Boot. The
private key is never part of the build. Instead, the build outputs the data to
sign, and you provide the signatures.

1. Create the PK, KEK and db keys and their `.auth` files as shown in
   [`loader.conf(5)`](https://www.freedesktop.org/software/systemd/man/latest/loader.conf.html#secure-boot-enroll),
   and configure them:

   ```nix
   boot.bootc.secureBoot = {
     enable = true;
     certificate = ./keys/db.pem;
     enrollKeys = ./keys/auto;
   };
   ```

2. Build the data to sign for systemd-boot, sign it with the db key, and set
   the signature:

   ```sh
   nix build .#nixosConfigurations.myhost.config.system.build.bootcSignedData.systemd-boot -o systemd-boot.data
   openssl dgst -sha256 -sign db.key -out signatures/systemd-boot.sig systemd-boot.data
   ```

   ```nix
   boot.bootc.secureBoot.signatures.systemd-boot = ./signatures/systemd-boot.sig;
   ```

3. Repeat step 2 with `uki` in place of `systemd-boot`. The order matters, as
   the signed systemd-boot is part of the image.

4. Build `system.build.bootcImage` as usual.

The UKI must be signed again after every change to the system. The
systemd-boot signature stays valid until systemd or the certificate changes.
The build will fail if a signature does not match.

`bootc install` copies the `enrollKeys` directory to the ESP. If the firmware
is in setup mode, systemd-boot will enroll the keys on first boot. This
happens automatically in a virtual machine, and from an entry in its boot menu
on other hardware.

> [!WARNING]
> Enrolling your keys replaces existing keys in the UEFI firmware. Without
> Microsoft's certificates, firmware of hardware such as graphics cards may no
> longer load. This can soft-brick a device. `loader.conf(5)` shows how to
> include them in the `.auth` files.

See [`nixos/tests/bootc/secure-boot.nix`](nixos/tests/bootc/secure-boot.nix)
for a complete example.

## Notes about state

All state outside of `/var` (including `/etc`) is reset or recreated on every
boot. Not all NixOS modules store their state in `/var` by default. Some need
to be configured to do this, for example:

- SSH host keys:

  ```nix
  services.openssh.hostKeys = [
    {
      path = "/var/lib/ssh/ssh_host_ed25519_key";
      type = "ed25519";
    }
  ];
  ```

- The machine ID, which otherwise would be regenerated on every boot. If the
  firmware reports a unique product UUID, you may set:

  ```nix
  boot.kernelParams = [ "systemd.machine_id=firmware" ];
  ```

- Users, groups and passwords changed at runtime.
  [userborn](https://github.com/nikstur/userborn) can persist this state in
  `/var`:

  ```nix
  services.userborn = {
    enable = true;
    passwordFilesLocation = "/var/lib/nixos";
  };
  ```

Alternatively, [preservation](https://github.com/nix-community/preservation)
can persist such paths from a directory in `/var`.

## Roadmap

- [x] Sealed image, digest and UKI.
- [x] Transient root over the image with persistent `/var`.
- [x] VM test booting a deployed disk.
- [x] Offline Secure Boot signing of the UKI and systemd-boot.
- [ ] Enroll Microsoft's certificates along with the db certificate.
- [ ] Automatic rollback: bootc does not support [boot counting](https://systemd.io/AUTOMATIC_BOOT_ASSESSMENT/) with the composefs backend yet.
- [ ] Create flashable disk images with [`image.repart`](https://github.com/NixOS/nixpkgs/blob/master/nixos/modules/image/repart.nix).
- [ ] TPM-bound encryption of the root partition.
- [ ] Immutable `/etc` with `system.etc.overlay` setting.
- [ ] Fully read-only root without a transient overlay.
- [ ] Upstream to nixpkgs?

## Development

```bash
direnv allow && direnv reload
just --list
```

or

```sh
nix fmt          # format
nix flake check  # build and run VM tests
nix run .#vm-secure-boot  # boot the Secure Boot VM and open a root shell
nix run .#dive-basic  # inspect the layers of the image of the 'basic' test with dive
```

## License

`nixos-bootc` is released under the [MIT License](LICENSE).
