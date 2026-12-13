# Pixel 6 (oriole)

This host uses the native ARM64 hardware support and locked Nixpkgs from
the sibling `android-nixos` checkout. Set `ANDROID_NIXOS` if it lives
elsewhere. Keep the Pixel out of `machines/`, which the server installer
enumerates. The main flake exposes `nixosModules.oriole` and
`lib.mkOriole port` so a local port checkout is optional for other hosts.
Run the commands below from the root of this repository.

## Add packages over Wi-Fi

Preview works with the local checkouts alone. Applying packages requires
the permanent stage 2 image with a persistent Nix store and home.
The command checks the mounts before downloading packages. The earlier
stage 1 installation and temporary RAM session cannot use this workflow.

Edit [packages.nix](packages.nix). Use packages with signed aarch64-linux
substitutes. Preview the exact store paths with the first command. The
second requires internet access on the Pixel, SSH enabled from Wi-Fi and
the paired Mac helper on PATH. Set `PIXEL_IP` if the address has changed.

```sh
scripts/oriole-packages
scripts/oriole-packages --apply
```

This adds missing packages to Luna's persistent profile without a reboot. It leaves other
packages alone. Removing an entry from the file does not uninstall it.
Run `ssh-pixel 'nix profile list'` to inspect the profile. Use
`nix profile remove NAME` in the shell to remove a package. The device
does not perform local builds. Protect the Mac's client key and keep
secrets out of the phone's unencrypted home.

## Change the system

Edit [default.nix](default.nix) for system packages and NixOS options.
The port provides the bootstrap, kernel constraints and local storage
checks. Keep the hostname, user ID, login shell and hardware settings.
Build on ARM64 Linux with Nix or Apple Silicon with Docker.

```sh
scripts/build-oriole ./result-oriole
```

This builds an initrd and compressed system archive. Neither file is
flashable. Changes to the system require a new paired image and an
explicitly reviewed installation. The volume and boot image check each
other's identity. Do not use nixos-anywhere, the server installer,
remote root, or nixos-rebuild switch for this phone. Consult
`devices/google-oriole/permanent.md` and `docs/recovery.md` in
android-nixos before changing the installed system.
