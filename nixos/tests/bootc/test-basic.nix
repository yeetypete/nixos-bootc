# Install the system's sealed image with bootc, boot the disk, then switch to
# an update and roll back.
{
  config,
  lib,
  nodes,
  testLib,
  ...
}:
{
  imports = [ ./node-installer.nix ];

  name = "bootc";

  nodes.machine = {
    imports = [ ./node-machine.nix ];
    # Share the update image from the host.
    virtualisation.sharedDirectories.update = {
      source = "${nodes.update.system.build.bootcImage}";
      target = "/run/update";
    };
  };
  # A second version of the system. Its image is used to test `bootc switch`.
  # It is never booted.
  nodes.update = {
    imports = [ ./node-machine.nix ];
    system.image.version = lib.mkForce "2";
  };

  testScript =
    # Python
    ''
      ${testLib.scripts.installAndBoot { install = testLib.scripts.installToDisk nodes.machine; }}

      ${config.breakpointHook}

      ${testLib.scripts.subtests nodes.machine}

      def booted_image() -> tuple[str, str]:
        version = machine.succeed(". /etc/os-release && echo $IMAGE_VERSION").strip()
        return bootc_booted()["composefs"]["verity"], version

      with subtest("bootc switches to an update and rolls back"):
        machine.succeed("touch /var/before-update")
        first, version = booted_image()
        t.assertEqual(version, "1")
        machine.succeed("mkdir -p /run/update && mount -t virtiofs -o ro update /run/update")

        machine.succeed("bootc switch --transport oci /run/update:latest >&2")
        machine.shutdown()
        machine.wait_for_unit("multi-user.target")
        second, version = booted_image()
        t.assertEqual(version, "2")
        t.assertNotEqual(first, second)

        machine.succeed("test -e /var/before-update")
        machine.succeed("bootc rollback >&2")
        machine.shutdown()
        machine.wait_for_unit("multi-user.target")
        t.assertEqual(booted_image(), (first, "1"))
    '';
}
