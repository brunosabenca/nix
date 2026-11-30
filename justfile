# just is a command runner, Justfile is very similar to Makefile, but simpler.
# Shamelessly stolen from https://nixos-and-flakes.thiscute.world/best-practices/simplify-nixos-related-commands

# Build and deploy this NixOS derivation
deploy:
    sudo nixos-rebuild --accept-flake-config switch --flake .

# Show what will be built vs fetched
dry hostname=`hostname`:
    nix build '.#nixosConfigurations.{{hostname}}.config.system.build.toplevel' --dry-run 2>&1

# Print all available just commands
help:
    @just --list

# Build and stage for next boot (use when critical components change)
boot:
    sudo nixos-rebuild --accept-flake-config boot --flake .

# Build and deploy this NixOS derivation
build:
    sudo nixos-rebuild --accept-flake-config build --flake .

# Build and deploy this NixOS derivation
test:
    sudo nixos-rebuild --accept-flake-config test --flake .

# Print debug info while attempting to build and deploy this NixOS derivation
debug:
    sudo nixos-rebuild --accept-flake-config build --flake . --show-trace --verbose --option eval-cache false

# Update all flake inputs (nixCats-nvim first, then main flake)
update:
    cd /home/bruno/git/nixCats-nvim && just update
    just noctalia-bump
    sudo nix flake update --accept-flake-config

# Bump noctalia to its latest release tag
noctalia-bump:
    #!/usr/bin/env bash
    set -euo pipefail
    latest=$(gh api repos/noctalia-dev/noctalia/releases/latest --jq .tag_name)
    current=$(grep -oP 'github:noctalia-dev/noctalia/\Kv[0-9.]+' flake.nix)
    if [ "$latest" != "$current" ]; then
        sed -i "s|github:noctalia-dev/noctalia/$current|github:noctalia-dev/noctalia/$latest|" flake.nix
        echo "noctalia: $current -> $latest"
    else
        echo "noctalia: $current is latest"
    fi

# Update a specific flake input
up input:
    sudo nix flake update {{ input }} --accept-flake-config

# Open a nix repl
repl:
    nix repl -f flake:nixpkgs

# Remove all generations older than 7 days
clean:
    sudo nix profile wipe-history --profile /nix/var/nix/profiles/system  --older-than 7d

# Garbage collect all unused nix store entries
gc:
    sudo nix-collect-garbage --delete-old
# Remove all old generations, refresh boot entries, and garbage collect
purge:
    sudo nixos-rebuild --accept-flake-config build --flake .
    sudo nix profile wipe-history --profile /nix/var/nix/profiles/system
    sudo nixos-rebuild --accept-flake-config boot --flake .
    sudo nix-collect-garbage --delete-old
    nix-collect-garbage --delete-old
