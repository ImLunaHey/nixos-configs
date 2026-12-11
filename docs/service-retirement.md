# Retire Anvil, Matrix, and NetBird

This change removes the three services from Nix, including Anvil's private flake
inputs and both its server/agent deployments, Matrix Synapse and its host PostgreSQL
service, and NetBird's clients, control plane, dashboard, relay, DNS, and policy
tooling. The unused encrypted `anvil_auth_secret` and `matrix_registration_secret`
entries are removed with SOPS. Pocket ID and the remaining applications stay.

## Cutover order

1. Keep the CI target list disabled during migration. The replacement workflow
   uses `TAILSCALE_DEPLOY_TARGETS`; the old NetBird variable does not enable it.
2. Back up retained application state and confirm administrative Tailscale SSH
   to the home servers and public SSH to Gateway. Do not deploy this revision
   over the VPN being removed.
3. Prepare the restrictive tailnet policy and enrol Gateway using its
   [bootstrap instructions](../machines/gateway/README.md). Verify both allowed
   media ports and denied SSH/storage/general HTTPS access to home servers.
4. Switch Gateway after verifying Nova's existing Tailscale 9443/9444 listeners.
   Public media then uses Tailscale while Nova's old configuration is still active.
5. Deploy Lake and then Nova in one maintenance window. ShelfRip's backend moves
   from its old address to `100.94.132.48:8787`; its public hostname will be
   unavailable between those two switches. Other private services retain Nova's
   existing Tailscale address. Deploy the other configured Linux hosts and Pulsar.
6. Verify Jellyfin playback and Pocket ID login, RomM access, ShelfRip Host/Origin
   behavior, Lake's display/health checks, and Gateway metrics via Lake. Check that
   the retired units no longer run, including Pulsar's Anvil server, agent,
   database, gateway, and backup launchd jobs. Remove any independently installed
   copies only after identifying them; Nix cannot remove unmanaged services.
7. Set up the new CI OAuth identity, pinned host-key entries, and target variable
   according to [.github/DEPLOYMENT.md](../.github/DEPLOYMENT.md), then test a manual
   deployment before resuming automatic deployments.

## External cleanup

Nix removes services, but these external settings need explicit cleanup after
verification:

- Remove the stale `matrix.flaked.org` and `netbird.flaked.org` DNS records.
  Cloudflare sync only upserts names and will not delete them.
- Remove retired Matrix/NetBird monitors from Uptime Kuma; its sync only adds
  monitors. Remove NetBird-specific clients/groups from Pocket ID after confirming
  they are not used by the retained applications.
- Revoke NetBird setup/API keys and remove `NETBIRD_SETUP_KEY` and
  `NETBIRD_DEPLOY_TARGETS` from GitHub settings. The SSH deployment key is retained,
  with a Tailscale source restriction and new host-key indexing.
- Disconnect/uninstall manually installed NetBird clients on Macs, phones, and
  TVs. They are outside this repository's managed Linux client configuration.
  Public Jellyfin/RomM keep their existing URLs; private apps require Tailscale.
- Remove retired Anvil integrations, DNS records, and manually configured agents
  where applicable. No hosted account or repository is deleted by this PR.

## Retained data

No activation script deletes databases, repositories, media, backups, or VPN state.
Lake's `/var/lib/anvil*` and PostgreSQL data, Pulsar's Anvil state/backups, Nova's
Synapse/PostgreSQL data and old dumps, and Gateway's `/var/lib/netbird-control-plane`
remain available for deliberate archival or later deletion. Existing backup
archives and Git history retain the retired secrets; this is not credential
revocation or secure erasure. Preserve recovery keys until archival is complete.

## Permanently retired hosts

Gilbert and Void are permanently offline and no longer deployment targets. Their
host configurations, Tower dashboard entries, Gilbert-specific NFS exports,
Minecraft input/password, and Void host-key restore files are removed. Their age
recipients are removed and the shared SOPS data key is rotated. Existing secret
values remain unchanged for the active machines; historical Git revisions still
contain previously shared secrets. Disk contents and backup archives are retained.

All current Nova storage mounts already point to Lake. No mount migration or
media deletion is part of retiring these hosts.

## Completed cleanup (2026-12-11)

- Removed the Matrix and NetBird Cloudflare records and the Matrix Kuma monitor.
  No NetBird, Anvil, Gilbert or Void monitors were present.
- Removed NetBird's Pocket ID client and its exclusive user group after taking
  a consistent database backup; retained application clients and users are unchanged.
- Revoked stored NetBird setup keys, expired its personal access tokens, and
  removed the old GitHub NetBird secret and deployment-target variable.
- Removed Gilbert and Void from Tailscale and removed Gilbert's policy alias and
  grant. The active media/telemetry/ShelfRip grants remain in place.
- The local NetBird client is disconnected, clearing its stale split-DNS rules.
  Client applications on other personal devices are outside Nix deployment.

Automatic deployment stays disabled until the dedicated Tailscale CI identity is
configured. Retired data, historical credentials in backups, and offline disks
are retained; revoking current access does not erase those archives.
