# Boot the machine from the Secure Boot test and open a root shell in it.
{
  lib,
  hostPkgs,
  nodes,
  ...
}:
let
  scripts = import ./scripts.nix;
in
{
  imports = [ ./test-secure-boot.nix ];

  name = lib.mkForce "bootc-shell";

  sshBackdoor.enable = true;

  testScript =
    lib.mkForce
      # Python
      ''
        ${scripts.installAndBoot nodes.machine}

        import subprocess

        serial_stdout_off()

        subprocess.run([
          "${lib.getExe hostPkgs.openssh_gssapi}", f"vsock-mux/{machine.vsock_host}",
          "-o", "User=root",
          "-F", "${hostPkgs.systemd}/lib/systemd/ssh_config.d/20-systemd-ssh-proxy.conf",
        ])
      '';
}
