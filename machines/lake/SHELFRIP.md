# ShelfRip on Lake

After deploying Lake and Nova, open `https://shelfrip.flaked.org`. Nova's existing
Caddy service terminates HTTPS alongside the other `flaked.org` applications.
It preserves Host and Origin and forwards over NetBird to Lake's dedicated
`100.66.200.157:8787` relay. The relay accepts only Nova (`100.66.196.73`) and
forwards to ShelfRip at `127.0.0.1:8765`. The app's external origin remains
`https://shelfrip.flaked.org`.

Lake does not bind ports 80/443 or manage certificates for ShelfRip. This avoids
conflicting with the existing listener on `100.94.132.48:443`. Its owner was not
identified remotely; this setup leaves it untouched.

Nova's existing Cloudflare sync updates the DNS-only A record to its Tailscale
address (`100.106.184.73`), and its existing DNS challenge handles certificates.
The NetBird DNS manifest maps the same hostname to Nova's NetBird address
(`100.66.196.73`); apply it through `scripts/sync-netbird-dns.py` using the normal
infrastructure DNS sync process for NetBird-only clients. DNS caches may retain
the old Lake address briefly after deployment. The standard deployment order
(Lake, then Nova) installs the backend before enabling the HTTPS route.

ShelfRip has no login: restrict the VPN's HTTPS access to trusted users, since
they can configure programs run by the service. Lake's relay checks the actual
source address, not client-supplied forwarding headers. The backend port is not
exposed on LAN or Tailscale.

## State and media

- Settings, catalog, logs and MakeMKV's home: `/var/lib/shelfrip` (service user only).
- Rip folder: `/mnt/storage/rips/shelfrip`.
- Movies: `/mnt/storage/media/movies`.
- TV shows: `/mnt/storage/media/shows`.
- Music: `/mnt/storage/media/music`.

Rips are staged separately, then filed into the existing libraries used by Nova.
All three destinations are set explicitly, so ShelfRip does not create a separate
library or guess folder names. Existing ownership (including the music container's
UID) is preserved. Storage setup enables POSIX ACLs on the backing ZFS datasets
if disabled, grants `shelfrip` access to existing files/directories in these three
libraries, and adds default ACLs for future additions. It does not follow symlinks
into unrelated storage. Only staging is owned by the service user.

Setup refuses to create directories on a non-ZFS filesystem when the pool is
unmounted. The application can write staging and these three library trees;
other media folders remain read-only in the service. To use another library,
also update the service's writable paths and filesystem permissions.

Initial settings disable auto-rip, auto-file, tray, sounds and the desktop window.
They are seeded only when `config.json` does not exist; later starts and upgrades
preserve UI settings. Review settings before inserting a disc. MakeMKV, cyanrip,
MKVToolNix, FFmpeg, HandBrake, Tesseract, udev and eject are on the service PATH.
Configure API keys through the UI as needed.

The MakeMKV licence is stored encrypted in `secrets/makemkv.json`, accessible to
Luna and Lake's SOPS age keys. At deployment SOPS exposes it only to the service
user; startup installs `app_Key` in `/var/lib/shelfrip/.MakeMKV/settings.conf`
(mode 0600, parent directory 0700). Other MakeMKV preferences are preserved.
The plaintext key is never embedded in a derivation or committed to Git.
To rotate it, edit the encrypted file with SOPS. A secret change restarts
ShelfRip, so apply rotations when no rip is active. OpenSubtitles password storage
requires an unlocked Secret Service session, which this headless service does not
provision. Ordinary ripping does not require it.

## Drives and first use

The `sg` driver loads at boot. The service joins the standard `cdrom` group, which
the system's udev rules use for optical block and matching SCSI generic devices.
This covers already-connected drives without requiring a reconnect or ownership
change. The service does not join `disk`; ordinary storage devices remain
inaccessible. Deploying this change restarts ShelfRip to apply the new service
groups, so deploy while no rip is active.

For fingerprints and TheDiscDB identification, manually mount the disc read-only
at a readable host path such as `/mnt/disc`. Mounting is not automatic. Unmounted
discs can still rip through MakeMKV. TheDiscDB's scanner is built from pinned
source and included on the service PATH. Leave the scanner setting empty to
discover it automatically. For mounted discs, ShelfRip runs it before ripping
and saves `disc.odm.json` alongside the rip metadata. Nothing is uploaded
automatically; upload the manifest yourself through TheDiscDB's contribution UI.

On Lake check `systemctl status shelfrip shelfrip-proxy` and
`journalctl -u shelfrip -u shelfrip-proxy`. On Nova check `caddy` and
`cloudflare-dns-sync`. Confirm DNS resolves to Nova and HTTPS is valid.
DNS/certificate changes happen on deployment. Confirm the app reports port 8765:
ShelfRip can select another port if it is occupied, while the proxy keeps a fixed
destination. The UI's Quit action is followed by a service restart; use
`systemctl stop shelfrip` to stop it until the next boot/start. Stopping or
restarting the service cancels active rips.

Validate discovery, a manual rip, cancellation and filing into the existing library
before enabling automation. Local configuration and fixture tests do not establish
physical-drive validation on Lake.

## Package and validation

ShelfRip's brrr.now notifications reuse Lake's SOPS `brrr_token`. Systemd loads
the root-owned secret as a service credential; before each start, a helper sets
`brrr_notify_url` and enables `notifications` in the existing runtime config.
Other settings, including disabled automatic ripping and filing, are preserved.
The config is written atomically with mode `0600`; the token is never embedded
in the Nix store. Token rotation requests a ShelfRip restart on deployment, so
deploy when no rip is active. Changes to these two notification settings in the
app are overridden at the next service start.

Test the helper without real credentials or network requests:

```sh
nix shell --inputs-from . nixpkgs#python3 --command \
  python -m unittest discover -s tests -p test_shelfrip_brrr.py
```

The source is pinned to upstream commit
`473fabde10fa9ce32058a9d0a36abe48badb2a20`, including Linux support and the explicit
external-origin change. Update the revision and hash in
`packages/shelfrip/default.nix` and rebuild to upgrade. The application is immutable.
The full upstream Python/JavaScript suite runs during the package build.

The scanner is pinned to TheDiscDb/web commit
`ac1a1d83325ac1000a51c967e2bd404f2b3be9f7` in `packages/thediscdb-scan`, with a
hashed NuGet dependency lockfile. Its upstream CLI tests run during the build.
Only its stable .NET 11 SDK/runtime come from the separate `nixpkgs-discscan`
input; the host package pin stays unchanged. When updating scanner dependencies,
run `nix build .#thediscdb-scan.fetch-deps -o scanner-fetch-deps`, then
`./scanner-fetch-deps packages/thediscdb-scan/deps.json`, and rebuild/test.

```sh
nix build .#shelfrip
SHELFRIP_PACKAGE="$PWD/result" nix shell nixpkgs#python312 --command \
  python -m unittest discover -s tests -p test_shelfrip.py
nix shell nixpkgs#python312 nixpkgs#acl --command \
  python -m unittest discover -s tests -p test_shelfrip_storage.py
nix shell nixpkgs#python312 --command \
  python -m unittest discover -s tests -p test_makemkv_license.py
nix eval --raw .#nixosConfigurations.lake.config.system.build.toplevel.drvPath
```

The installed-package test starts the real headless server with temporary state,
checks the page and proxy Host/Origin rules, preserves disabled automation, and
verifies shutdown on SIGTERM. It does not rip media.
The storage test uses real ACL operations on temporary files with simulated ZFS
metadata. It checks existing ownership/content, inherited access, symlink
exclusion, repeat runs and refusal to create paths without a mounted ZFS pool.

To test the packaged scanner through ShelfRip's actual discovery and supervised
manifest-generation code using upstream DVD metadata fixtures:

```sh
nix build .#shelfrip -o result-shelfrip
nix build .#thediscdb-scan -o result-scanner
SHELFRIP_PACKAGE="$PWD/result-shelfrip" \
THEDISCDB_SCAN_PACKAGE="$PWD/result-scanner" \
THEDISCDB_SCAN_SOURCE="$(nix eval --raw .#thediscdb-scan.src.outPath)" \
  nix shell nixpkgs#python312 --command \
  python -m unittest discover -s tests -p test_shelfrip_scanner.py
```

This verifies a real DVD manifest, PATH discovery and failed-scan cleanup without
a physical drive, network uploads or video payloads. Physical-drive scanner
validation remains a deployment check.

The proxy regression test uses evaluated configuration and a real local Caddy
process. It verifies that Lake no longer enables the HTTPS Caddy service, DNS
points to Nova, the relay preserves Host/Origin, and non-Nova peers are rejected
even with forged forwarding headers. Build the generated relay unit first:

```sh
nix build --impure --expr '(builtins.getFlake (toString ./.)).nixosConfigurations.lake.config.systemd.units."shelfrip-proxy.service".unit'
nix eval --impure --json --file tests/shelfrip-proxy-config.nix > /tmp/shelfrip-proxy-topology.json
SHELFRIP_PROXY_TOPOLOGY=/tmp/shelfrip-proxy-topology.json \
CADDY="$(nix eval --raw .#nixosConfigurations.lake.pkgs.caddy.outPath)/bin/caddy" \
  nix shell nixpkgs#python312 --command \
  python -m unittest discover -s tests -p test_shelfrip_proxy.py
```

With an optical drive connected, verify the evaluated service groups against its
block and SCSI-generic device permissions without opening either node:

```sh
nix eval --json .#nixosConfigurations.lake.config.systemd.services.shelfrip.serviceConfig.SupplementaryGroups > /tmp/shelfrip-optical-groups.json
SHELFRIP_SERVICE_GROUPS=/tmp/shelfrip-optical-groups.json \
  nix shell nixpkgs#python312 --command \
  python -m unittest discover -s tests -p test_shelfrip_optical.py
```

This requires passwordless sudo for a short-lived process with the service's
identity and groups. It also checks that ordinary SCSI disk nodes remain denied.
