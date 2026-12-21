{
  lib,
  pkgs,
  test,
  name ? "shell",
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

    dir=$(realpath -m "$STATE_DIR/vm-${name}")
    if [ -L "$dir" ]; then
      rm -rf "$(realpath "$dir")" "$dir"
      rm -rf "$dir"
    fi

    # The test driver and QEMU create Unix sockets in this directory. A
    # socket path must be shorter than 108 bytes, so the directory is in
    # /var/tmp, with a link from the state directory.
    # Must be absolute: the test driver starts QEMU with the state directory
    # as cwd.
    tmp=$(mktemp -d)
    mkdir -p "$(dirname "$dir")"
    ln -sfn "$tmp" "$dir"

    export XDG_RUNTIME_DIR="$tmp"
    ${driverScript} "$@"
  ''
