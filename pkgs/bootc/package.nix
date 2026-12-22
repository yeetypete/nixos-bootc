{
  lib,
  bootc,
  fetchFromGitHub,
  rustPlatform,
  makeWrapper,
  dosfstools,
  e2fsprogs,
  skopeo,
  systemd,
  util-linux,
  withPre615 ? true,
  # Kernels before 6.12 cannot mount an erofs image from a file, so
  # bootc-initramfs-setup attaches the image to a loop device.
  withPre612 ? false,
}:

bootc.overrideAttrs (
  finalAttrs: previousAttrs: {
    version = "1.17.7";

    src = fetchFromGitHub {
      owner = "bootc-dev";
      repo = "bootc";
      tag = "v${finalAttrs.version}";
      hash = "sha256-vsdC7202IjnsWOGLq3zViL5o1eTbqf1lwFFt6rMlM8g=";
    };
    cargoDeps = rustPlatform.fetchCargoVendor {
      inherit (finalAttrs) src;
      hash = "sha256-aDwyTz3bHOqlvhyU8DgGqKhl0FfQXJBtEWe4PpKSpao=";
    };
    # nixpkgs' patch for 1.6.0 is already in this version.
    patches = [ ];

    cargoBuildNoDefaultFeatures = true;
    cargoBuildFeatures = [
      "install-to-disk"
    ]
    ++ lib.optional withPre615 "pre-6.15"
    # composefs' `rhel9` feature: mount the erofs image through a loop device
    # (/dev/loop-control), and use the pre-6.15 mount code.
    ++ lib.optional withPre612 "bootc-initramfs-setup/rhel9";
    cargoBuildFlags = previousAttrs.cargoBuildFlags ++ [
      "-p"
      "bootc-initramfs-setup"
    ];
    # The tests build the default features, which need SELinux.
    doCheck = false;

    outputs = [
      "out"
      "initramfs"
    ];
    nativeBuildInputs = previousAttrs.nativeBuildInputs ++ [ makeWrapper ];

    postInstall = (previousAttrs.postInstall or "") + ''
      moveToOutput bin/bootc-initramfs-setup "$initramfs"
      install -D -m 0644 -t $initramfs/lib/systemd/system crates/initramfs/bootc-root-setup.service
      substituteInPlace $initramfs/lib/systemd/system/bootc-root-setup.service \
        --replace-fail /usr/lib/bootc/initramfs-setup $initramfs/bin/bootc-initramfs-setup

      # Install systemd units the composefs backend uses.
      install -D -m 0644 -t $out/lib/systemd/system \
        systemd/bootc-finalize-staged.service \
        systemd/bootc-finalize-staged-hold.service
      substituteInPlace $out/lib/systemd/system/*.service \
        --replace-fail /usr/bin/bootc $out/bin/bootc
    '';

    postFixup = (previousAttrs.postFixup or "") + ''
      wrapProgram $out/bin/bootc --prefix PATH : ${
        lib.makeBinPath [
          dosfstools
          e2fsprogs
          skopeo
          systemd
          util-linux
        ]
      }
    '';
  }
)
