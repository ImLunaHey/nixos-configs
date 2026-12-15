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

## Launcher and lock screen

[default.nix](default.nix) selects two independent layouts. Replace
[launcher.nix](launcher.nix) or [lockscreen.nix](lockscreen.nix) with a Nix
expression returning a background and a list of widgets. You can use Nix
functions to generate a grid or import another layout. For instance, a
minimal launcher file can contain just these two controls.

```nix
{
  background = "102430";
  widgets = [
    { kind = "system"; text = "System"; bounds = [ 60 400 960 180 ]; bg = "384960"; }
    { kind = "power"; text = "Power"; bounds = [ 60 620 960 180 ]; bg = "384960"; }
  ];
}
```

Each widget takes `bounds = [ left top width height ]` in 1080 × 2400
portrait pixels. Colours are six hex digits without a leading hash.
`fg` sets text colour, `bg` fills a tile and `radius` rounds it. Valid
font sizes are 30, 38, 44, 64 and 108. Text is centred, printable ASCII
up to 48 characters. Leave space for translations and changing readings.
A screen has at most 48 non-overlapping rectangles.

- Both screens support `text`, `panel`, `battery`, `clock` and `date`.
  The clock uses system UTC. Early boot only establishes a build-time
  lower bound, so it may be inaccurate.
- Launcher buttons use `sketch`, `watch`, `wifi`, `batteryApp`, `system`,
  `power` or `lock`. Give each a label in `text` and a background. Keep
  System and Power accessible. `slot` and `storage` display status.
- Lock screens require one each of `prompt`, `dots`, `erase` and digits
  `"0"` through `"9"`. Key labels come from the renderer. Only the
  keypad accepts input. No widget executes a shell command.

Run `scripts/switch-oriole` to build and validate the layout. An older
bootstrap ignores the file until a separately installed renderer is in
place. With the renderer, `scripts/switch-oriole --apply` or `--rollback`
changes both layouts in one generation. A layout change locks the screen.
Older generations without the file use the built-in keypad and original
Home screen. Keep your PIN when rolling back.

On first use set and confirm six digits on the phone. Subsequent boots
and waking from display sleep require that PIN. There is currently no
on-screen reset or PIN change. Never put the PIN in this repository.
This guards the touchscreen. The unlocked bootloader, unencrypted disk,
paired SSH access and signed deployment authority remain separate.

## Tailscale

Join Wi-Fi, start the paired local SSH service, then run
`ssh-pixel oriole-tailscale-login` and approve the device privately.
Use `ssh-pixel 'tailscale status'` to check the result. Incoming
connections are blocked, Tailscale SSH is off and the Wi-Fi resolver
stays in use. Rejoin Wi-Fi after a reboot. Login state lives in a
root-only directory on unencrypted storage under /nix/var. Revoke
the node if the phone is lost or before handing it to someone else.
A generation rollback does not erase this identity.
