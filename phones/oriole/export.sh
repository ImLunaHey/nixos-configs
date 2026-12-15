#!/bin/sh
# Executed inside the ARM builder. No deployment or SSH key is available.
set -eu
export NIX_CONFIG="experimental-features = nix-command flakes"
expr='(import (builtins.toPath (builtins.getEnv "HOST_MODULE") + "/system.nix")
  (builtins.getFlake ("path:" + builtins.getEnv "PORT"))).config.system.build.toplevel'
nix build --impure --expr "$expr" -o "$OUT/result"
target=$(readlink "$OUT/result")
trap 'rm -f "$OUT/result"' EXIT
test -f "$target/oriole-abi"
printf '%s\n' "$target" > "$OUT/target"
test -s "$OUT/known" || exit 0
nix-store -qR "$target" > "$OUT/closure"
# Select only local paths. Data from SSH can omit a path, never supply one.
set --
while IFS= read -r path; do
    if ! grep -Fqx -- "$path" "$OUT/known"; then
        set -- "$@" "$path"
    fi
done < "$OUT/closure"
if [ "$#" -gt 0 ]; then
    nix-store --export "$@" > "$OUT/bundle"
else
    : > "$OUT/bundle"
fi
