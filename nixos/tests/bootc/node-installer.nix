{ nodes, ... }:
{
  nodes.installer = {
    virtualisation = {
      cores = 2;
      memorySize = 4096;

      emptyDiskImages = [ 8192 ];

      containers.enable = true;
    };
    environment.systemPackages = [ nodes.machine.boot.bootc.package ];
  };
}
