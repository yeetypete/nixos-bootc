{
  description = "Boot NixOS from sealed bootc images";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  inputs.disko.url = "github:nix-community/disko";
  inputs.disko.inputs.nixpkgs.follows = "nixpkgs";

  outputs =
    {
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

      treefmt =
        pkgs:
        pkgs.nixfmt-tree.override {
          settings.formatter.nixf-diagnose = {
            command = lib.getExe pkgs.nixf-diagnose;
            options = [ "--auto-fix" ];
            includes = [ "*.nix" ];
            # Ensure nixfmt cleans up after nixf-diagnose.
            priority = -1;
          };
        };

    in
    {
      lib = import ./lib;

      nixosModules = {
        bootc = ./nixos/modules/bootc.nix;
        default = self.nixosModules.bootc;
      };

      nixosConfigurations.example = lib.nixosSystem {
        modules = [
          self.nixosModules.default
          ./examples/sealed-root.nix
          { nixpkgs.hostPlatform = "x86_64-linux"; }
        ];
      };

      nixosConfigurations.example-luks = lib.nixosSystem {
        modules = [
          self.nixosModules.default
          disko.nixosModules.disko
          ./examples/sealed-root.nix
          ./examples/luks-ext4.nix
          { nixpkgs.hostPlatform = "x86_64-linux"; }
        ];
      };

      packages = forAllSystems (
        system:
        lib.packagesFromDirectoryRecursive {
          inherit (nixpkgs.legacyPackages.${system}) callPackage;
          directory = ./pkgs;
        }
      );

      apps = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          vms = {
            vm-normal = {
              type = "app";
              program = lib.getExe (
                self.lib.start-vm {
                  inherit pkgs lib;
                  name = "normal";
                  test = pkgs.testers.runNixOSTest ./nixos/tests/bootc/test-shell-normal.nix;
                }
              );
              meta.description = "Start vm 'normal'.";
            };

            vm-luks = {
              type = "app";
              program = lib.getExe (
                self.lib.start-vm {
                  inherit pkgs lib;
                  name = "luks";
                  test = pkgs.testers.runNixOSTest {
                    imports = [
                      ./nixos/tests/bootc/test-shell-luks.nix
                    ];
                    node.specialArgs.diskoModule = disko.nixosModules.disko;
                  };
                }
              );
              meta.description = "Start vm 'luks'.";
            };
          };

          dive =
            let
              pkgs = nixpkgs.legacyPackages.${system};
              image = self.checks.${system}.image;
              # Dive cannot read an OCI image layout, only a Docker archive.
              archive =
                pkgs.runCommand "${image.name}-docker-archive.tar"
                  {
                    nativeBuildInputs = [ pkgs.skopeo ];
                  }
                  ''
                    HOME=$TMPDIR skopeo --insecure-policy --tmpdir $TMPDIR copy \
                      oci:${image}:latest docker-archive:$out:nixos:latest
                  '';
              runDive = pkgs.writeShellApplication {
                name = "dive-image";
                runtimeInputs = [ pkgs.dive ];
                text = ''exec dive --source docker-archive ${archive} "$@"'';
              };
            in
            {
              dive = {
                type = "app";
                program = lib.getExe runDive;
                meta.description = "Inspect the example composefs image with dive";
              };
            };
        in
        vms // dive
      );

      formatter = forAllSystems (system: treefmt nixpkgs.legacyPackages.${system});

      checks = forAllSystems (
        system:
        let
          inherit (nixpkgs.legacyPackages.${system}.testers) runNixOSTest;
        in
        lib.mapAttrs' (name: lib.nameValuePair "package-${name}") self.packages.${system}
        // {
          formatting = (treefmt nixpkgs.legacyPackages.${system}).check self;

          vm-test-basic = runNixOSTest ./nixos/tests/bootc/test-basic.nix;
          vm-test-secure-boot = runNixOSTest ./nixos/tests/bootc/test-secure-boot.nix;
          vm-test-luks = runNixOSTest {
            imports = [ ./nixos/tests/bootc/test-luks.nix ];
            node.specialArgs.diskoModule = disko.nixosModules.disko;
          };
          vm-test-luks-btrfs = runNixOSTest {
            imports = [ ./nixos/tests/bootc/test-luks-btrfs.nix ];
            node.specialArgs.diskoModule = disko.nixosModules.disko;
          };

          image = self.checks.${system}.vm-test-basic.nodes.machine.system.build.bootcImage;
        }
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
    };
}
