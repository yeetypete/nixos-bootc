{
  description = "Boot NixOS from sealed bootc images.";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  inputs.disko.url = "github:nix-community/disko";
  inputs.disko.inputs.nixpkgs.follows = "nixpkgs";

  outputs =
    inputs@{
      self,
      nixpkgs,
      disko,
    }:
    let
      inherit (nixpkgs) lib;
      forAllSystems = lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
      ];

      bootcLib = import ./lib;
      testLib = bootcLib.tests;

      # The VM tests, the VM apps, the images of the VM tests and the dive apps
      # for these images of one system.
      mkRepo =
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};

          mkTest =
            modules:
            testLib.mkNixOSTest {
              inherit
                pkgs
                testLib
                inputs
                modules
                ;
            };

          # Make an app that starts the VM of the test `test-<name>.nix` with
          # a root shell at the breakpoint.
          mkVm = name: {
            type = "app";
            program = lib.getExe (
              bootcLib.vm.mkStart {
                inherit pkgs lib name;
                test = testLib.mkNixOSTestDebug {
                  inherit pkgs testLib inputs;
                  modules = [ ./nixos/tests/bootc/test-${name}.nix ];
                };
              }
            );
            meta.description = "Start vm '${name}'.";
          };

          tests = {
            vm-test-basic = mkTest [ ./nixos/tests/bootc/test-basic.nix ];
            vm-test-basic-nix = mkTest [ ./nixos/tests/bootc/test-basic-with-nix.nix ];
            vm-test-secure-boot = mkTest [ ./nixos/tests/bootc/test-secure-boot.nix ];
            vm-test-luks-ext4 = mkTest [ ./nixos/tests/bootc/test-luks-ext4.nix ];
            vm-test-luks-btrfs = mkTest [ ./nixos/tests/bootc/test-luks-btrfs.nix ];
          };

          vms = {
            vm-basic = mkVm "basic";
            vm-secure-boot = mkVm "secure-boot";
            vm-luks-ext4 = mkVm "luks-ext4";
            vm-luks-btrfs = mkVm "luks-btrfs";
          };

          images = lib.concatMapAttrs (testName: test: {
            "image-${lib.removePrefix "vm-test-" testName}" = test.nodes.machine.system.build.bootcImage;
          }) tests;

          dives = lib.concatMapAttrs (
            imageName: image:
            let
              name = "dive-${lib.removePrefix "image-" imageName}";
            in
            {
              ${name} = bootcLib.dive.mkDiveApp {
                inherit name image pkgs;
                description = "Inspect the image '${imageName}' with dive.";
              };
            }
          ) images;
        in
        {
          inherit
            tests
            vms
            images
            dives
            ;
        };

      repo = forAllSystems mkRepo;

      nixosModules = {
        bootc = ./nixos/modules/bootc.nix;
        default = nixosModules.bootc;
      };

      nixosConfigurations = {
        example = lib.nixosSystem {
          modules = [
            nixosModules.default
            ./examples/sealed-root.nix
            { nixpkgs.hostPlatform = "x86_64-linux"; }
          ];
        };

        example-luks = lib.nixosSystem {
          modules = [
            nixosModules.default
            disko.nixosModules.disko
            ./examples/sealed-root.nix
            ./examples/luks-ext4.nix
            { nixpkgs.hostPlatform = "x86_64-linux"; }
          ];
        };
      };

      packages = forAllSystems (
        system:
        lib.packagesFromDirectoryRecursive {
          inherit (nixpkgs.legacyPackages.${system}) callPackage;
          directory = ./pkgs;
        }
      );

      apps = forAllSystems (system: repo.${system}.vms // repo.${system}.dives);

      formatter = forAllSystems (
        system:
        bootcLib.format.treefmt {
          pkgs = nixpkgs.legacyPackages.${system};
          inherit lib;
        }
      );

      checks = forAllSystems (
        system:
        {
          formatting = self.formatter.${system}.check self;
        }
        // repo.${system}.tests
        // repo.${system}.images
        // lib.concatMapAttrs (name: pkg: { "package-${name}" = pkg; }) packages.${system}
      );

      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = [ pkgs.just ];
          };
        }
      );
    in
    {
      lib = bootcLib;
      inherit
        repo
        nixosModules
        nixosConfigurations
        packages
        apps
        formatter
        checks
        devShells
        ;
    };
}
