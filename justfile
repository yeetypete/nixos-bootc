set shell := ["bash", "-cue"]
set positional-arguments
set dotenv-load := true
root_dir := justfile_directory()
flake_dir := root_dir
output_dir := root_dir / ".output"
config := root_dir / ".output"
build_dir := root_dir / "build"
shell := env("SHELL", "zsh")

vm_state_dir := env("STATE_DIR", output_dir / "vms/run")

default:
    just --list

# Clean all files.
[group("general")]
clean-all:
    git clean -dfX

# Run the VM.
[group("nix")]
vm name="secure-boot" *args:
    #!/usr/bin/env bash
    args=("${@:2}")
    # Must be absolute: the test driver starts QEMU
    # with the state directory as cwd.
    export STATE_DIR="$(realpath -m "{{vm_state_dir}}")"
    nix run "{{flake_dir}}#vm-{{name}}" -- "${args[@]}"


