{
  lib,
  writeShellScriptBin,
  testers,
  testName ? "shell",
}:
let
  driverScript = lib.getExe (testers.runNixOSTest ../../nixos/tests/bootc/test-${testName}.nix)
    .driver;
in
writeShellScriptBin "start-vm-${testName}"
  # Bash
  ''
    # Must be absolute: the test driver starts QEMU
    # with the state directory as cwd.
    [ -n "$STATE_DIR" ] || {
       echo "Env. variable 'STATE_DIR' not set, take default."
       STATE_DIR=".output/vms/run"
    }

    dir=$(realpath -m "$STATE_DIR/${testName}")
    install -d -m 700 "$dir"

    export XDG_RUNTIME_DIR="$dir"
    ${driverScript} "$@"
  ''
