let
  # Make a script that inspects the OCI image layout `image` with dive.
  mkDive =
    {
      name ? "dive-image",
      image,
      pkgs,
    }:
    let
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
    in
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [ pkgs.dive ];
      text = ''exec dive --source docker-archive ${archive} "$@"'';
    };

  # Make a flake app that runs the script of `mkDive`.
  mkDiveApp =
    {
      name ? "dive-image",
      image,
      pkgs,
      description ? "Inspect the image with dive.",
    }:
    {
      type = "app";
      program = pkgs.lib.getExe (mkDive {
        inherit name image pkgs;
      });
      meta = { inherit description; };
    };
in
{
  inherit mkDive mkDiveApp;
}
