{
  # Make a start script to launch VM properly where the state is kept in the output folder.
  mkStart =
    {
      name,
      test,
      lib,
      pkgs,
    }:
    let
      driverScript = lib.getExe test.driver;
    in
    pkgs.writeShellScriptBin "start-vm-${name}"
      # Bash
      ''
        [ -n "$STATE_DIR" ] || {
           echo "Env. variable 'STATE_DIR' not set, take default."
           STATE_DIR=".output/vms/run"
        }

        dir=$(realpath -ms "$STATE_DIR/vm-${name}")
        if [ -L "$dir" ]; then
          rm -rf "$(realpath "$dir")" "$dir"
        fi
        mkdir -p "$(dirname "$dir")"

        # The test driver and QEMU create Unix sockets in this directory.
        # The whole temp directory must be lowercase due to vsock-mux and openssh which
        # convert it to lowercase (hostname) etc.
        tmp=$(mktemp -u | tr 'A-Z' 'a-z')
        mkdir -m 700 "$tmp" || exit 1
        ln -sfn "$tmp" "$dir"

        export XDG_RUNTIME_DIR="$tmp"
        ${driverScript} "$@"
      '';
}
