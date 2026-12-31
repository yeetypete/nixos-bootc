{ lib, ... }:
{
  imports = [
    ../../modules/bootc.nix
    ../../../examples/sealed-root.nix
  ];

  virtualisation = {
    cores = 2;
    memorySize = 4096;

    directBoot.enable = false;
    mountHostNixStore = false;
    useEFIBoot = true;
    fileSystems = lib.mkForce { };
  };
}
