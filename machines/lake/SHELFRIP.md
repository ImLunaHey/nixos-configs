# ShelfRip on Lake

After deployment, open `https://selfrip.flaked.org` over Tailscale. Caddy binds
only Lake's Tailscale address and preserves Host and Origin. ShelfRip listens on
`127.0.0.1:8765`, with `SHELFRIP_EXTERNAL_ORIGIN=https://selfrip.flaked.org`.
The shared Cloudflare DNS module creates a DNS-only A record pointing to
`100.94.132.48`. Caddy obtains and renews HTTPS certificates through Cloudflare
DNS challenges using the existing encrypted `cloudflare_api_token` secret.
HTTP redirects to HTTPS; the former port 8787 endpoint is removed.
ShelfRip has no login: restrict access to trusted
users in the tailnet policy, since they can configure programs run by the service.
The proxy is not exposed over LAN or NetBird.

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

The `sg` driver loads at boot. Udev grants `shelfrip` access to optical block and
matching SCSI generic devices, including newly connected drives. Other storage
devices retain their permissions. Reconnect a drive after first deployment if it
still has its previous permissions.

For fingerprints and TheDiscDB identification, manually mount the disc read-only
at a readable host path such as `/mnt/disc`. Mounting is not automatic. Unmounted
discs can still rip through MakeMKV. TheDiscDB's scanner is built from pinned
source and included on the service PATH. Leave the scanner setting empty to
discover it automatically. For mounted discs, ShelfRip runs it before ripping
and saves `disc.odm.json` alongside the rip metadata. Nothing is uploaded
automatically; upload the manifest yourself through TheDiscDB's contribution UI.

Check `systemctl status shelfrip caddy cloudflare-dns-sync` and
`journalctl -u shelfrip -u caddy -u cloudflare-dns-sync`. Confirm DNS resolves to
Lake's Tailscale address and HTTPS is valid. DNS/certificate changes happen on
deployment, not when opening this PR. Confirm the app reports port 8765:
ShelfRip can select another port if it is occupied, while the proxy keeps a fixed
destination. The UI's Quit action is followed by a service restart; use
`systemctl stop shelfrip` to stop it until the next boot/start. Stopping or
restarting the service cancels active rips.

Validate discovery, a manual rip, cancellation and filing into the existing library
before enabling automation. This change does not deploy to Lake or establish
physical-drive validation there.

## Package and validation

The source is pinned to upstream commit
`c5f9c23d04a13c1d4071fc244564452fd6666fb9`, including Linux support and the explicit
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
