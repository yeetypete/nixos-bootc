{
  treefmt =
    { lib, pkgs }:
    pkgs.nixfmt-tree.override {
      settings.formatter.nixf-diagnose = {
        command = lib.getExe pkgs.nixf-diagnose;
        options = [ "--auto-fix" ];
        includes = [ "*.nix" ];
        # Ensure nixfmt cleans up after nixf-diagnose.
        priority = -1;
      };
    };
}
