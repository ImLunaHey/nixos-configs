# Nix-managed Tailscale policy

Terranix generates the OpenTofu configuration. Merges to `main` run the trusted
GitHub deployment workflow: connect over Tailscale, apply the policy on Lake,
verify access again, then deploy the selected hosts. Policy failure blocks all
host deployments. PR validation never receives production credentials.

The flake pins Terranix, OpenTofu comes from pinned nixpkgs, and the stack has a
provider version plus a checksum lock for Linux x86-64 and Apple Silicon.
The authoritative state is on Lake at
`/var/lib/nixos-configs/provisioning/tailscale`, owned by root with mode 0700.
The policy OAuth client lives in SOPS, decrypted only on Lake at
`/run/secrets/tailscale-policy`; it is independent of OpenBao and absent from
GitHub runner environments. The GitHub enrollment client is separate.

One workflow concurrency group serializes policy plus host deployment. A Linux
`flock` also serializes the entire OpenTofu operation, including manual commands.
The `deploy` command requires an existing imported state, saves an encrypted
snapshot before and after its plan/apply, applies only its saved plan, and removes
the plan afterward. It never imports or replaces an unknown policy automatically.

Snapshots remain in the state's `backups/` directory. GitHub copies the latest
encrypted snapshot off-host as a 90-day Actions artifact on every run, including
failed runs when Lake is reachable. Only Luna and Lake's age identities can
decrypt it. Preserve the SOPS identity and take a long-lived off-host copy when
retiring the repository; artifact retention is not indefinite.

Lake must be online to apply policy, so automated deployments pause if it is
unavailable. Existing admin SSH/LAN access remains the recovery path. Do not
create independent writable state on a laptop or another runner. The Darwin
wrapper remains available for credential-free configuration validation.

## Tailscale adoption and changes

`../tailnet-policy.nix` owns the **entire** tailnet policy. It imports the existing
telemetry fragment and replaces unrestricted member access with explicit grants.
Tailscale still manages device enrolment and addresses. Unlisted connections are
denied; return traffic for an allowed connection does not need a reverse grant.

- Luna's account (`ImLunaHey@github`) can administer the six fleet machines over
  key-authenticated SSH (TCP 22), use Nova's private applications (TCP 80/443),
  control OBS (Nova TCP 4455/5900), access T3 (Lake/Tower TCP 3773), and use Tower's
  inference API (TCP 8080). Luna can also access Lake's authenticated SMB shares,
  including Time Machine, on TCP 445 (for example, `smb://lake/files`), and
  Home Assistant at `http://lake:8124` over Tailscale.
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

No direct database, Redis, NFS, raw application-backend or arbitrary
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

## First adoption and operator recovery

Merge-to-deploy is enabled only after bootstrap. Follow
[deployment setup](../../.github/DEPLOYMENT.md) to install the scoped credentials
and SSH keys, import the existing policy, and verify access before setting the
GitHub target list. Preserve the original live policy separately for rollback.

On Lake, run administrative OpenTofu commands against the same state and runtime
credentials used by automation. For example, from a trusted checkout:

```sh
sudo -n env XDG_STATE_HOME=/var/lib sh -c '
  set -eu
  set -a
  . /run/secrets/tailscale-policy
  set +a
  exec /run/current-system/sw/bin/nix run "$1" -- import tailscale_acl.fleet acl
' sh "path:$PWD#infra-tailscale"
```

Import exactly once. Then use `plan -out=reviewed.tfplan`, `show reviewed.tfplan`,
and `apply reviewed.tfplan` with the same command prefix, or `deploy` for the
locked, backed-up plan/apply sequence. Relative plan filenames are inside the
state directory. Before first apply, compare with the access list above and
incorporate later console edits. Verify UDP/TCP DNS, SSH, private HTTPS, cache,
telemetry and previews, plus guest/backend denials. Keep LAN recovery open.

CI runs offline allow/deny checks against audited identity/tag fixtures and
rejects wildcard selectors, ranges and all-port permissions. The provider also
validates syntax and access tests against live identities during plan; offline
checks do not replace that validation. `prevent_destroy` and
`reset_acl_on_destroy = false` prevent resetting policy through resource deletion.

To recover lost state, stop automatic deployments by clearing the target variable,
decrypt an off-host snapshot with an existing Luna/Lake age identity, and restore
`terraform.tfstate` to Lake's protected state directory. Restore its SOPS bootstrap
credentials as well. Run a plan and reconcile with the live tailnet before
re-enabling deployment; restoring state alone does not roll back live policy.

## Validation

```sh
nix build .#checks.x86_64-linux.infrastructure
nix run .#infra-tailscale -- validate
```

PR CI performs credential-free checks. Live plans and applies run on Lake with its scoped credentials;
PR validation never gets production credentials.
When updating providers, regenerate `locks/<stack>.hcl` with
`tofu providers lock -platform=linux_amd64 -platform=darwin_arm64` in an isolated
directory containing the new generated configuration, then review the lock diff.
