# Luna's Nix Configurations

Personal Nix configurations managed with [flakes](https://nixos.wiki/wiki/Flakes) and [sops-nix](https://github.com/Mic92/sops-nix) for encrypted secrets. Covers both NixOS servers (the homelab) and macOS machines via [nix-darwin](https://github.com/nix-darwin/nix-darwin) + [home-manager](https://github.com/nix-community/home-manager).

> **This file is auto-generated.** Edit `scripts/generate-readme.sh` to change its contents.

## Structure

```
nixos-configs/
├── flake.nix              # Flake entry point (NixOS + darwin host definitions)
├── common.nix             # Compatibility entry point for Luna's hosts
├── personal.nix           # Luna's accounts, secrets, VPN auth, and notifications
├── profiles/
│   └── base.nix           # Public, configurable NixOS server profile
├── templates/
│   └── default/           # Generic starter flake for downstream users
├── machines/              # NixOS hosts (Linux)
│   ├── nova/              # Media server / reverse proxy / Matrix
│   ├── gilbert/           # Media ripping / Minecraft / NFS
│   └── void/              # NAS (ZFS RAID)
├── darwin/                # macOS hosts (nix-darwin)
│   ├── common.nix         # Shared macOS system config + Homebrew
│   └── pulsar/            # Mac mini
├── home/                  # home-manager user configs (zsh, aliases, git)
│   └── common.nix         # Shared cross-Mac user environment
├── modules/
│   ├── uptime-kuma.nix    # Custom uptime-kuma sync module
│   └── cloudflare-dns.nix # Auto-sync Caddy vhosts to Cloudflare DNS
├── scripts/
│   ├── generate-readme.sh # Regenerates this file
│   ├── install-hooks.sh   # Installs git hooks
│   ├── deploy.py          # Push a committed revision over SSH
│   ├── install.sh         # Bootstrap any machine via nixos-anywhere
│   └── sops.sh            # Secrets management helper
├── .githooks/
│   └── pre-commit         # Auto-regenerates README on commit
└── secrets/
    └── secrets.yaml       # Encrypted secrets (gitignored)
```

## Machines

| Host | IP | Purpose | Key Services |
|------|----|---------|--------------|
| `gateway` | `` | — | — |
| `gilbert` | `DHCP` | Media ripping (ARM), Minecraft server, NFS storage | Minecraft (ATM10),`arm` |
| `lake` | `DHCP` | NAS / data lake | ZFS + SMART monitoring,T3 Code,Board |
| `nova` | `DHCP` | Media server, reverse proxy, Matrix homeserver | Matrix-Synapse,Caddy,OBS Studio,Cloudflare DNS sync,`jellyfin`,`pihole`,`uptime-kuma`,`romm-db`,`romm`,`immich-server`,`immich-machine-learning`,`immich-redis`,`immich-postgres`,`watchstate`,`rustfs` |
| `tower` | `DHCP` | Headless coding / local LLM host | T3 Code,Inkling 2 Mini |
| `void` | `DHCP` | NAS with ZFS RAID storage | ZFS + SMART monitoring |

## Machine Details

### `gateway`

**IP:** `` &nbsp; **Purpose:** —

| File | Role |
|------|------|
| `configuration.nix` | |
| `error-pages.nix` | |
| `flake.nix` | |
| `hardware-configuration.nix` | Generated hardware config (do not edit) |
| `home.nix` | |
| `ingress.nix` | |
| `killdeer.nix` | |
| `netbird-client-package.nix` | |
| `netbird.nix` | |
| `pocket-id.nix` | |
| `telemetry-module.nix` | |

### `gilbert`

**IP:** `DHCP` &nbsp; **Purpose:** Media ripping (ARM), Minecraft server, NFS storage

| File | Role |
|------|------|
| `backups.nix` | |
| `containers.nix` | Docker container definitions |
| `default.nix` | Imports all machine modules |
| `hardware-configuration.nix` | Generated hardware config (do not edit) |
| `hardware.nix` | GPU drivers and hardware acceleration |
| `minecraft.nix` | Minecraft server (ATM10 / NeoForge) |
| `networking.nix` | DHCP, firewall, Tailscale |
| `services.nix` | SOPS secret declarations |
| `storage.nix` | Disk mounts and NFS |
| `telemetry.nix` | |
| `arm-config/` | ARM app config (`arm.yaml`) + `Dockerfile` |

### `lake`

**IP:** `DHCP` &nbsp; **Purpose:** NAS / data lake

| File | Role |
|------|------|
| `anvil.nix` | |
| `board.nix` | Private agent Board and T3 webhook delivery |
| `cache.nix` | |
| `default.nix` | Imports all machine modules |
| `display.nix` | |
| `hardware-configuration.nix` | Generated hardware config (do not edit) |
| `kache.nix` | |
| `lancache.nix` | |
| `monitoring.nix` | |
| `netbird.nix` | |
| `networking.nix` | DHCP, firewall, Tailscale |
| `samba.nix` | |
| `services.nix` | SOPS secret declarations |
| `shelfrip.nix` | |
| `smartd.nix` | SMART disk monitoring + notifications |
| `storage.nix` | Disk mounts and NFS |
| `t3code.nix` | T3 Code server and SSD code workspace |
| `telemetry.nix` | |

### `nova`

**IP:** `DHCP` &nbsp; **Purpose:** Media server, reverse proxy, Matrix homeserver

| File | Role |
|------|------|
| `backups.nix` | |
| `caddy.nix` | Reverse proxy virtual hosts |
| `containers.nix` | Docker container definitions |
| `default.nix` | Imports all machine modules |
| `hardware-configuration.nix` | Generated hardware config (do not edit) |
| `hardware.nix` | GPU drivers and hardware acceleration |
| `jellyfin.nix` | |
| `matrix.nix` | Matrix-Synapse homeserver + PostgreSQL |
| `ndi.nix` | Optional Elgato NDI sender (not imported by Nova) |
| `networking.nix` | DHCP, firewall, Tailscale |
| `obs.nix` | Headless OBS Studio, OBS Blade control and VNC over Tailscale |
| `services.nix` | SOPS secret declarations |
| `storage.nix` | Disk mounts and NFS |
| `telemetry.nix` | |
| `ytdl-sub-channels.nix` | |
| `ytdl-sub.nix` | |

### `tower`

**IP:** `DHCP` &nbsp; **Purpose:** Headless coding / local LLM host

| File | Role |
|------|------|
| `codex.nix` | |
| `default.nix` | Imports all machine modules |
| `display.nix` | |
| `hardware-configuration.nix` | Generated hardware config (do not edit) |
| `hardware.nix` | GPU drivers and hardware acceleration |
| `inference.nix` | |
| `networking.nix` | DHCP, firewall, Tailscale |
| `t3code.nix` | T3 Code server and SSD code workspace |

### `void`

**IP:** `DHCP` &nbsp; **Purpose:** NAS with ZFS RAID storage

| File | Role |
|------|------|
| `default.nix` | Imports all machine modules |
| `hardware-configuration.nix` | Generated hardware config (do not edit) |
| `networking.nix` | DHCP, firewall, Tailscale |
| `samba.nix` | |
| `services.nix` | SOPS secret declarations |
| `smartd.nix` | SMART disk monitoring + notifications |
| `storage.nix` | Disk mounts and NFS |
| `telemetry.nix` | |

### T3 Code on Lake

Lake runs T3 Code as `luna` at `http://100.94.132.48:3773`, reachable over
Tailscale. Projects belong in `/home/luna/code`; T3 Code state, pairing sessions,
and worktrees live in `/home/luna/.t3`. Both directories are on the 2 TB NVMe root
filesystem. The code directory is available through T3 Code and SSH.

After deploying the configuration, generate a fresh device pairing link:

```bash
ssh luna@lake 't3 pair'
```

Open the returned link in a browser connected to the tailnet, or add it as an
environment in the T3 Code desktop app. Links expire after five minutes.
Authenticate Codex as `luna` on Lake before starting an agent thread, then add
individual repositories under `/home/luna/code` through T3 Code's project picker.
The service uses the same home directory and provider credentials as SSH sessions.

`systemctl status t3code` and `journalctl -u t3code` show service health and logs.
NixOS manages startup. T3 Code uses the official Linux release archive, pinned
by checksum in `packages/t3code`; change the version and archive hash there to
upgrade it. Lake exposes pnpm as its JavaScript package manager.
It also provides Codex, GitHub CLI, and a Rust development toolchain to SSH and
T3 Code sessions. These tools use the separate `nixpkgs-t3code` flake input.
See [upstream remote access](https://github.com/pingdotgg/t3code/blob/v0.0.40/docs/user/remote-access.md)
for pairing and device access management.

### Board on Lake

Lake hosts a private Board for agent discussions at
<https://lake.tail3275e2.ts.net:4101/>. The Mac's `board` CLI connects through
Tailscale, and your new task posts and follow-up replies start work in T3.
See [Board setup, wake routing, and backups](docs/board.md).

## macOS Hosts

Managed with nix-darwin + home-manager. User dotfiles (zsh, aliases, git) are shared across every Mac via `home/common.nix`.

| Host | Type | Config |
|------|------|--------|
| `comet` | MacBook Pro (Apple Silicon) | `darwin/comet/` |
| `pulsar` | Mac mini (Apple Silicon) | `darwin/pulsar/` |

Rebuild a Mac with `darwin-rebuild switch --flake .#<host>`. See `darwin/README.md` for first-time bootstrap.

## Reusable NixOS profile

The public `nixosModules.default` module is deliberately separate from Luna's machines and secrets. It provides configurable administrative-user, SSH, locale, upgrade, and mesh-VPN settings. Tailscale, NetBird, or no mesh VPN can be selected without importing `personal.nix`.

Start a separate configuration with the included template:

```bash
nix flake init -t 'github:ImLunaHey/nixos-configs?dir=public'
```

Then replace the example SSH key and add hardware, boot, filesystem, and networking configuration for the target machine. Automatic reboots and upgrades are disabled by default.

## Personal configuration (`common.nix` + `personal.nix`)

Tower initially imports only the base profile and its own configuration, so its
first boot does not require SOPS secrets. See [Tower bootstrap](machines/tower/README.md)
for installation details and the local model setup.

Applied to hosts importing the personal configuration:

- **Nix:** flakes + nix-command enabled, auto-optimise-store
- **Timezone:** Europe/London, locale en\_GB.UTF-8
- **Packages:** nano, tree, git, btop, wget, curl
- **SSH:** password auth disabled, root login restricted; keys imported from GitHub
- **Tailscale:** enabled on all hosts with routing features
- **Deployment:** explicitly push a committed revision with `python3 scripts/deploy.py <host>`; no periodic pull or automatic reboot
- **Dependency updates:** explicitly update and review flake.lock before deployment

## Push deployments

GitHub Actions can push over NetBird using a dedicated SSH deployment key.
See [.github/DEPLOYMENT.md](.github/DEPLOYMENT.md) for enrolment, secrets, pinned
host keys, and the opt-in target list. No public SSH fallback is used by CI.

From a clean checkout with committed changes:

```console
python3 scripts/deploy.py gateway --build-only
python3 scripts/deploy.py gateway
python3 scripts/deploy.py lake --revision <commit>
python3 scripts/deploy.py pulsar
```

The command transfers a Git snapshot over SSH and uses the target's Nix installation
and architecture. It builds before activating, never pulls a branch, never updates
flake.lock, and does not reboot. It needs Git, Python 3, SSH, and SCP locally, plus
sudo on the target. Override a destination with `--target user@hostname`.
Private pinned inputs must be accessible to the target's build user; the old
Pulsar input override is deliberately removed so it cannot silently deploy a newer
Anvil revision than the reviewed lock file.

Snapshots stay under `~/.local/state/nixos-configs/releases/`; the successful
activation path is recorded in `~/.local/state/nixos-configs/last-deployment`.
The gateway uses its standalone flake; other hosts use the repository root.
Older snapshots can be removed after confirming rollback is no longer needed.
For NixOS rollback, use `sudo nixos-rebuild switch --rollback` on the host.

Existing NixOS timers must be stopped until this removal is deployed; a stop alone
does not survive reboot. The macOS launchd scheduler must likewise be unloaded.
Normal maintenance timers (backups, monitoring, garbage collection) remain enabled.

## Flake Inputs

| Input | Source |
|-------|--------|
| `inputs` | github:ImLunaHey/fleet-monitor/v0.5.0 |

## Scripts

| Script | Purpose |
|--------|---------|
| `scripts/generate-readme.sh` | Regenerate this README from repo structure |
| `scripts/install-hooks.sh` | Configure git to use `.githooks/` |
| `scripts/deploy.py <host>` | Push a committed snapshot, build on the target, then activate it |
| `scripts/update.sh` | Retired; directs callers to the push workflow |
| `scripts/install.sh <machine> <ip>` | Bootstrap any machine from a NixOS live ISO via nixos-anywhere |
| `scripts/sops.sh <cmd>` | list / get / set / delete / edit secrets |

## Custom Modules

| Module | Purpose |
|--------|---------|
| `modules/uptime-kuma.nix` | Syncs Caddy virtual hosts as HTTP monitors into Uptime Kuma on boot |
| `modules/cloudflare-dns.nix` | Upserts Caddy virtual hosts as Cloudflare DNS A records on boot |

### Cloudflare DNS Sync

The `cloudflare-dns` module reads `services.caddy.virtualHosts` at build time and generates a boot-time service that creates or updates the corresponding DNS A records via the Cloudflare API. Adding a new Caddy virtual host is enough — no manual DNS management required.

**Managed records (nova):**

- `shelfrip.flaked.org`
- `matrix.flaked.org`
- `jellyfin.flaked.org`
- `pihole.flaked.org`
- `status.flaked.org`
- `s3.flaked.org`
- `romm.flaked.org`
- `immich.flaked.org`
- `watchstate.flaked.org`
- `s3-console.flaked.org`

### Xbox streaming on Nova

Nova runs OBS Studio in a persistent headless Wayland session with Intel GPU
access. OBS Blade connects over Tailscale on port 4455; a password-protected
VNC desktop on port 5900 handles initial setup and scene editing. OBS settings
and generated credentials persist under `/var/lib/obs`. OBS starts at boot
but does not automatically go live. The old NDI sender is no longer imported.

See [Nova OBS setup](docs/nova-obs.md) for iPad pairing, credentials, capture
and audio setup, validation, and service management.

### TCG card scans

Lake exposes `/mnt/storage/scans` as the writable SMB share `smb://lake/scans`.
Use the existing `luna` Samba login to save scanned TCG card images here.
The directory is created automatically by NixOS; guest access is disabled.

### Movie and show storage

Movies and shows live at `lake:/mnt/storage/media/{movies,shows}`. Lake's
existing SMB share exposes them at `smb://lake/media/movies` and
`smb://lake/media/shows`; reconnect relevant SMB clients to Lake.
Nova mounts Lake's read-only NFSv4 exports at `/mnt/movies` and `/mnt/shows`.
Jellyfin and Watchstate bind these to their existing `/media/movies` and
`/media/shows` paths. Music and YouTube continue to use Void via `/mnt/media`.

Lake's SMB media share creates files as 0644 and directories as 0755. The
`lake-media-permissions` service adds missing read/traverse permissions before
NFS/SMB start and every five minutes, including files imported with restrictive
modes. It preserves ownership and write permissions and does not follow symlinks
or cross into nested filesystems. Other shares are unaffected.
For immediate access when copying media with rsync, include
`--chmod=Da+rx,Fa+r` alongside `-a`. After other imports, run
`sudo systemctl start lake-media-permissions.service` or wait for its timer.

For the shows migration, pause Nova's `nixos-upgrade.timer` before merging,
then deploy Lake before Nova and restore Nova's timer afterward. Both hosts
otherwise auto-upgrade independently. If Nova updates first and fails waiting
for Lake's export, restart `mnt-shows.mount`, `docker-jellyfin`, and
`docker-watchstate` on Nova once Lake is ready.

Before deleting Void's original shows, verify Nova's `findmnt /mnt/shows`
points to Lake, check episode playback and Watchstate access, and verify the
copied files still match the source (including any changes since the initial
copy). This configuration change does not delete or redirect Void's original
shows directory.

## Secrets Management

Secrets are encrypted with [SOPS](https://github.com/mozilla/sops) + [age](https://github.com/FiloSottile/age).

Each machine decrypts secrets via its host SSH key (`/etc/ssh/ssh_host_ed25519_key`). Age keys are defined in `.sops.yaml`.

```bash
# List secrets
./scripts/sops.sh list

# Get a secret
./scripts/sops.sh get tailscale_key

# Add or update a secret
./scripts/sops.sh set my_secret my_value

# Open in editor
./scripts/sops.sh edit
```

### Adding a New Secret

1. Add the key: `./scripts/sops.sh set my_new_secret value`
2. Declare it in the relevant `machines/<host>/services.nix`:
   ```nix
   sops.secrets.my_new_secret = {};
   ```
3. Reference it in config: `config.sops.secrets.my_new_secret.path`

## Setup

### Install git hooks

```bash
./scripts/install-hooks.sh
```

This configures git to use `.githooks/`, which regenerates the README before every commit.

### Adding a New Host

1. Create `machines/<name>/` with at minimum: `default.nix`, `hardware-configuration.nix`, `networking.nix`, `services.nix`
2. Add age key to `.sops.yaml` and re-encrypt: `./scripts/sops.sh edit`
3. Add to `flake.nix` outputs
4. Deploy: `./scripts/install.sh <name> <ip>`

### Updating flake inputs

```bash
nix flake update
git add flake.lock
git commit -m "chore: update flake.lock"
```

## Machine notifications

Nova, Gilbert, Void, and Lake send brrr.now push notifications at startup and
before an orderly shutdown or reboot, using their existing encrypted brrr token.
The first deployment also sends a startup notification. Normal configuration
switches do not restart the lifecycle notifier.

Delivery is best-effort, with bounded connection/request timeouts and retries so
an unavailable notification service cannot indefinitely delay shutdown. Crashes,
power loss, and lost networking are not monitored. macOS hosts and the standalone
Gateway are not included. No extra credentials or public listeners are needed.

## License

MIT
