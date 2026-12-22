let
  # Declare `breakpointHook`: Python code that a test script inserts at the
  # point where a debug run stops. The hook is empty in a normal run.
  breakpointModule =
    { lib, ... }:
    {
      options.breakpointHook = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "Python code that the test script runs at its breakpoint.";
      };
    };

  # Enable the SSH backdoor and set the breakpoint hook to a root shell in the
  # machine.
  debugModule =
    {
      lib,
      hostPkgs,
      testLib,
      ...
    }:
    {
      sshBackdoor.enable = true;
      breakpointHook = testLib.scripts.sshShell { inherit lib hostPkgs; };
    };

  # Run a NixOS test that imports `modules`. Every test module receives
  # `testLib` and `inputs` as module arguments.
  mkNixOSTest =
    {
      pkgs,
      testLib,
      inputs,
      modules ? [ ],
    }:
    pkgs.testers.runNixOSTest {
      imports = [
        breakpointModule
        {
          _module.args = { inherit testLib inputs; };
        }
      ]
      ++ modules;
    };

  # Run a NixOS test that imports `modules`, with a root shell in the machine
  # at the breakpoint steps.
  mkNixOSTestDebug =
    {
      pkgs,
      testLib,
      inputs,
      modules ? [ ],
    }:
    mkNixOSTest {
      inherit pkgs testLib inputs;
      modules = modules ++ [ debugModule ];
    };

in
{
  inherit mkNixOSTest mkNixOSTestDebug;
}
