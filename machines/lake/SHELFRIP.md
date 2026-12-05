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
- Library folder: `/mnt/storage/media/shelfrip`.

Only these new media subdirectories are owned by `shelfrip`. Existing media and
Samba ownership are unchanged; the existing root-backed Samba shares can access
the new folders. Storage setup refuses to create directories unless `/mnt/storage`
is on ZFS. To use another library, also update the service's writable paths and
filesystem permissions.

Initial settings disable auto-rip, auto-file, tray, sounds and the desktop window.
They are seeded only when `config.json` does not exist; later starts and upgrades
preserve UI settings. Review settings before inserting a disc. MakeMKV, cyanrip,
MKVToolNix, FFmpeg, HandBrake, Tesseract, udev and eject are on the service PATH.
Configure API keys through the UI as needed.

MakeMKV licensing is separate: install its licence in
`/var/lib/shelfrip/.MakeMKV/settings.conf`, owned by `shelfrip` with mode 0600.
Do not commit licence keys or API credentials. OpenSubtitles password storage
requires an unlocked Secret Service session, which this headless service does not
provision. Ordinary ripping does not require it.

## Drives and first use

The `sg` driver loads at boot. Udev grants `shelfrip` access to optical block and
matching SCSI generic devices, including newly connected drives. Other storage
devices retain their permissions. Reconnect a drive after first deployment if it
still has its previous permissions.

For fingerprints and TheDiscDB identification, manually mount the disc read-only
at a readable host path such as `/mnt/disc`. Mounting is not automatic. Unmounted
discs can still rip through MakeMKV. The optional TheDiscDB scanner is not bundled.

Check `systemctl status shelfrip caddy cloudflare-dns-sync` and
`journalctl -u shelfrip -u caddy -u cloudflare-dns-sync`. Confirm DNS resolves to
Lake's Tailscale address and HTTPS is valid. DNS/certificate changes happen on
deployment, not when opening this PR. Confirm the app reports port 8765:
ShelfRip can select another port if it is occupied, while the proxy keeps a fixed
destination. The UI's Quit action is followed by a service restart; use
`systemctl stop shelfrip` to stop it until the next boot/start. Stopping or
restarting the service cancels active rips.

Validate discovery, a manual rip, cancellation and filing into the new library
before enabling automation. This change does not deploy to Lake or establish
physical-drive validation there.

## Package and validation

The source is pinned to upstream commit
`c5f9c23d04a13c1d4071fc244564452fd6666fb9`, including Linux support and the explicit
external-origin change. Update the revision and hash in
`packages/shelfrip/default.nix` and rebuild to upgrade. The application is immutable.
The full upstream Python/JavaScript suite runs during the package build.

```sh
nix build .#shelfrip
SHELFRIP_PACKAGE="$PWD/result" nix shell nixpkgs#python312 --command \
  python -m unittest discover -s tests -p test_shelfrip.py
nix eval --raw .#nixosConfigurations.lake.config.system.build.toplevel.drvPath
```

The installed-package test starts the real headless server with temporary state,
checks the page and proxy Host/Origin rules, preserves disabled automation, and
verifies shutdown on SIGTERM. It does not rip media.
