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

## Switch the running system

The first installation needs the permanent stage 2 build with generation
selection and a separate deployment public key. The paired SSH key
alone cannot authorize a system switch. Keep both private keys outside
Git and the Nix store. The deployment key grants the ability to run
arbitrary code as root through a signed system, so review local changes
in both repositories before applying them.

Edit [default.nix](default.nix) for NixOS services and system packages.
Keep the hostname, user ID, shell, hardware settings and switch module.
Build on ARM64 Linux with Nix or Apple Silicon with Docker. The host
also needs Python 3 and OpenSSH with SSH signature support.

```sh
# Build and print the target without contacting a phone.
scripts/switch-oriole
# Enable SSH on the Pixel first. Keep it powered and wait for OK.
scripts/switch-oriole --apply
# Switch back to the previous successful generation.
scripts/switch-oriole --rollback
```

Set `ORIOLE_SIGNING_KEY` to override the Mac default of
`~/Library/Application Support/android-nixos/ssh/oriole/deploy`.
Only the public half goes to the port's private packer with
`--deploy-public`. The Docker build receives neither private key.
This is a separate workflow from the server installer.

The Mac compares the running closure to the new one, exports the
missing store paths and signs the target, digest, size and a fresh
challenge. The phone verifies the signature and export before importing.
The activation service runs `nixos-rebuild switch --store-path` locally
on the Pixel. The 256 MiB limit applies to the uncompressed export.
The phone can stay offline apart from the local SSH connection.

A successful switch updates the system profile and the next boot
selection on userdata. The service tries to restore the prior generation
on activation failure. If a switched boot stops before the service
confirms startup, the next boot selects the original seed. A hang may
still require a manual restart. Rollback changes system generations only.
It cannot undo application migrations, changes to home files or hardware
side effects. Ordinary /var state remains temporary.

After a lost reply, check before retrying.

```sh
ssh-pixel 'readlink -f /run/current-system; systemctl is-active oriole-switch.service'
```

## Build the initial image

```sh
scripts/build-oriole ./result-oriole
```

This builds an initrd and compressed archive. Neither file is flashable.
Changes to the kernel, early UI, firmware or bootstrap still need a
separately reviewed paired installation. Consult
`devices/google-oriole/permanent.md` and `docs/recovery.md` in
android-nixos before changing the installed image.
