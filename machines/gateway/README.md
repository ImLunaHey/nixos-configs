# Pocket ID and public services on Killdeer

Gateway hosts Caddy, Pocket ID, the authenticated flaked home page, and public
Jellyfin/RomM ingress. It joins the existing Tailscale network for private
upstreams and telemetry. Pocket ID remains the applications' identity provider.

- Public IPv4: `23.150.68.231`
- SSH recovery: `ssh luna@23.150.68.231`
- Private hostname: `gateway.tail3275e2.ts.net`
- Persistent Tailscale IPv4: `100.91.55.91`
- Public DNS: `id.flaked.org`, `flaked.org`, `jellyfin.flaked.org`, and
  `romm.flaked.org` point to Gateway.

This directory is an independent flake. The provider's cloud-init networking,
QEMU guest agent, and `plover` recovery account remain configured.

## Tailnet policy and enrolment

Before switching the gateway, create `tag:gateway` with administrative tag owners
and a narrow policy. Review the **entire** existing policy: grants are additive,
so a default allow-all rule defeats these limits. Preserve existing administrator
access while ensuring these are the only gateway-initiated home-server flows:

| Source | Destination | Allowed traffic |
| --- | --- | --- |
| `tag:gateway` | Nova `100.106.184.73` | TCP 9443 (Jellyfin), 9444 (RomM) |
| Tower `100.75.169.97` | `tag:gateway` | TCP 8099 (telemetry) |
| `tag:github-deploy` | Enrolled deployment targets | TCP 22 |

Gateway must not carry `tag:server`, advertise subnet routes, or be an exit node.
Keep Gateway denied access to home-server SSH, storage, and Nova's general 443
listener. Test these denials before removing the previous transport.

Gateway has no stored Tailscale enrolment secret in Git. If it is not enrolled,
use the package from a build of this flake to run a temporary daemon while the
current services remain active. From this directory:

```sh
sudo nixos-rebuild build --flake .#gateway --no-write-lock-file
tailscale_package=$(nix eval --raw .#nixosConfigurations.gateway.pkgs.tailscale.outPath)
sudo install -d -m 0700 /var/lib/tailscale
sudo install -d -m 0755 /run/tailscale
sudo systemd-run --unit=tailscale-bootstrap \
  "$tailscale_package/bin/tailscaled" \
  --state=/var/lib/tailscale/tailscaled.state \
  --socket=/run/tailscale/tailscaled.sock
sudo "$tailscale_package/bin/tailscale" up \
  --hostname=gateway --advertise-tags=tag:gateway --accept-dns=false
```

Complete the displayed login flow with an authorized account, or use a restricted,
non-ephemeral auth key supplied securely outside shell history. Verify the device
has only `tag:gateway` and that its name is exactly `gateway` rather than a
collision-suffixed name. Check the two allowed upstreams with certificate validation:

```sh
curl --fail --resolve jellyfin.flaked.org:9443:100.106.184.73 https://jellyfin.flaked.org:9443/health
curl --fail --resolve romm.flaked.org:9444:100.106.184.73 https://romm.flaked.org:9444/
```

Then stop the temporary daemon immediately before activation; the managed service
uses the same state and socket paths:

```sh
sudo systemctl stop tailscale-bootstrap
sudo nixos-rebuild switch --flake .#gateway --no-write-lock-file
```

Confirm private SSH and public media access. From Tower, verify HTTP 200 from
`http://gateway.tail3275e2.ts.net:8099/api/metrics`. Tower uses MagicDNS and polls
Gateway directly. The complete policy and tests are managed through
`infrastructure/tailnet-policy.nix` and `infrastructure/provisioning/README.md`.
Gateway's standalone
flake repeats Tower's source address; keep it aligned with `infrastructure/tailscale.nix`.
Nova does not trust arbitrary tailnet peers' forwarded client-address headers;
public requests are attributed to Gateway until a specific trusted proxy identity
is configured. TLS upstream certificate verification remains enabled.

## Public firewall and first login

The public firewall admits TCP 22, 80 and 443. Pocket ID and OAuth2 Proxy bind
loopback. Telemetry is source-restricted to Tower on `tailscale0` and also checked
by the application's allowlist. The former public VPN relay/STUN ports are closed.

On a fresh installation, `/var/lib/gateway-bootstrap/access.caddy` restricts
Pocket ID setup. Allow your administrative source IP, register the initial Pocket
ID administrator, and then empty that file and reload Caddy. Existing installations
retain their current access file. Application OIDC clients and secrets remain in
Pocket ID and application state; the home proxy reads its root-only environment
file at `/var/lib/flaked-home/oauth2.env`.

## State and recovery

Back up `/var/lib/pocket-id` (including its encryption key), `/var/lib/flaked-home`,
`/var/lib/caddy`, `/var/lib/gateway-bootstrap`, and `/var/lib/tailscale` securely.
Take a consistent Pocket ID database backup. These directories are not recreated
by copying the Nix configuration, and provider replication is not an off-host
backup. An off-host backup schedule still needs configuring.

Deploy with `python3 scripts/deploy.py gateway` from the repository root; it uses
public SSH for recovery and archives this standalone flake. Dependencies stay
locked. Inspect `systemctl --failed` and verify public sign-in/media access after
activation. See [the retirement checklist](../../docs/service-retirement.md) for
state retention and external DNS/credential cleanup.
