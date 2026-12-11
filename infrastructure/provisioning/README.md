# Nix-managed Tailscale policy

Terranix generates an OpenTofu configuration for the Tailscale policy. Applying
the remote API configuration is an explicit operation, separate from
`nixos-rebuild` and from untrusted PR CI.

The flake pins Terranix, OpenTofu comes from pinned nixpkgs, and the stack has a
provider version plus a checksum lock for Linux x86-64 and Apple Silicon.
The `infra-tailscale` command keeps state under
`$XDG_STATE_HOME/nixos-configs/provisioning/` (default `~/.local/state/...`), with
directory permissions 0700 and umask 077. Back up those directories securely.
Run applies from one designated operator account; local state does not coordinate
independent machines. A shared backend is required before automated applies.

## Tailscale adoption and changes

`../tailnet-policy.nix` owns the **entire** tailnet policy. It imports the existing
telemetry fragment and replaces unrestricted member access with explicit grants.
Tailscale still manages device enrolment and addresses. Unlisted connections are
denied; return traffic for an allowed connection does not need a reverse grant.

- Luna's account (`ImLunaHey@github`) can administer the six fleet machines over
  key-authenticated SSH (TCP 22), use Nova's private applications (TCP 80/443),
  control OBS (Nova TCP 4455/5900), access T3 (Lake/Tower TCP 3773), and use Tower's
  inference API (TCP 8080).
- Luna and Rachel can query Nova's DNS on **both TCP and UDP 53**. Tower has its
  own DNS grant. Lake, Nova and Gateway use LAN/provider DNS with `accept-dns=false`.
- Tower alone polls the five fleet agents on TCP 8099.
- Ephemeral `tag:github-deploy` runners can reach only Tower, Lake, Nova and Gateway
  on TCP 22, as listed in `../deployment-targets.json`. They use GitHub's DNS and
  have no grants to applications, previews, caches, databases, or Mac SSH.
- Nova, Comet and Pulsar can download from Lake's Nix cache on TCP 5000. Tower and
  Gateway do not configure that cache. Lake's own cache access is local.
- Gateway can reach only Nova's dedicated Jellyfin/RomM proxy ports (TCP 9443/9444).
  Nova can reach Lake's ShelfRip upstream (TCP 8787).
- Rachel has DNS and Jellyfin-only access through Nova TCP 9443. The old raw
  Jellyfin port 8096 is loopback-only and no longer granted. Use the public
  `https://jellyfin.flaked.org` URL, or the private TLS listener on port 9443;
  Nova's general port 443 also serves administrative applications and is not
  granted to guests. Existing application authentication still applies.
- Lake's existing Serve preview ports, enumerated in `../lake-preview-ports.nix`,
  and Tower's preview on TCP 443 remain reachable **only by Luna's account**.
  New preview ports require explicit policy changes, not an open port range.

No direct database, Redis, NFS, SMB, raw application-backend or arbitrary
member-to-member access is granted. LAN traffic is outside the tailnet policy;
this does not change the existing LAN storage/firewall rules. The fleet uses
OpenSSH, so the unused Tailscale SSH rules are removed. The deployment tag has
its narrow SSH grant, but workflow activation still requires credentials, host
key setup, and a target list per [deployment instructions](../../.github/DEPLOYMENT.md).

Public Funnel capability is removed, including the old `tag:factory-funnel`
permission. Keep that tag's ownership definition until Lake is retagged, but it
confers no access. **During cutover**, save Lake's `tailscale serve status --json`
and convert its existing 8443 Funnel to private Serve, keeping the same upstream:

```sh
sudo tailscale funnel --https=8443 off
sudo tailscale serve --bg --https=8443 http://127.0.0.1:18090
```

Run those commands on Lake only after confirming the saved configuration still
maps 8443 to that upstream. Do not reset all Serve listeners. Verify the preview
from Luna's account and verify its public Funnel URL is no longer accessible.

Supply a policy read/write credential at runtime using `TAILSCALE_API_KEY` or
the provider's OAuth environment variables. Never put credentials in Nix files.

```sh
nix run .#infra-tailscale -- import tailscale_acl.fleet acl
nix run .#infra-tailscale -- plan -out=reviewed.tfplan
nix run .#infra-tailscale -- show reviewed.tfplan
nix run .#infra-tailscale -- apply reviewed.tfplan
```

Import first; `overwrite_existing_content = false` prevents adopting by blindly
replacing the live policy. Before the first apply, compare the imported policy
with the explicit access list above. Incorporate any later console edits first.
Save the original policy securely for rollback, keep the local LAN SSH recovery
path available, and verify DNS over UDP/TCP, SSH, private HTTPS, cache downloads,
telemetry and previews after applying. Confirm guest/backend denials as well.
CI runs the allow/deny tests offline against audited identity/tag fixtures and
rejects wildcard selectors, ranges and all-port permissions. This deliberately
limited regression checker is not a replacement for Tailscale's validator:
the provider validates syntax and access tests against live identities during a
credentialed plan. Review device ownership and tags before the first apply.
`prevent_destroy` and `reset_acl_on_destroy = false` protect against resetting the
policy during resource deletion. Review the plan before applying.

Commands run in the stack's state directory, so relative plan filenames above
refer to that directory. The wrapper never applies automatically.

## Validation

```sh
nix build .#checks.x86_64-linux.infrastructure
nix run .#infra-tailscale -- validate
```

PR CI performs credential-free checks. Live plans and applies require operator
credentials and the live tailnet; PR validation never gets production credentials.
When updating providers, regenerate `locks/<stack>.hcl` with
`tofu providers lock -platform=linux_amd64 -platform=darwin_arm64` in an isolated
directory containing the new generated configuration, then review the lock diff.
