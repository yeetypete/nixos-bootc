{ ... }: {
  virtualisation = {
    emptyDiskImages = [ 8192 ];
    memorySize = 1048;

    cores = 4;
    containers.enable = true;
  };
}
