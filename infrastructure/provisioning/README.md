# Nix-managed control planes

NixOS deploys the services. Terranix generates OpenTofu configurations for the
Tailscale policy and Infisical resources. Applying either remote API configuration
is an explicit operation, separate from `nixos-rebuild` and from untrusted PR CI.

The flake pins Terranix, OpenTofu comes from pinned nixpkgs, and each stack has a
provider version plus a checksum lock for Linux x86-64 and Apple Silicon.
The `infra-*` commands keep separate state under
`$XDG_STATE_HOME/nixos-configs/provisioning/` (default `~/.local/state/...`), with
directory permissions 0700 and umask 077. Back up those directories securely.
Run applies from one designated operator account; local state does not coordinate
independent machines. A shared backend is required before automated applies.

## Tailscale adoption and changes

`../tailnet-policy.nix` owns the **entire** tailnet policy. It imports the existing
telemetry fragment and preserves member access, shared media access, SSH rules,
tags, Funnel attributes and tests. The new access is Nova → Lake TCP 8086 for the
private Infisical proxy. Tailscale still manages device enrolment and addresses.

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
with the generated one: the only intended permission change is Nova → Lake 8086,
plus its access tests. Incorporate any later console edits first.
The provider validates policy syntax and access tests during a live plan.
`prevent_destroy` and `reset_acl_on_destroy = false` protect against resetting the
policy during resource deletion. Review the plan before applying.

Commands run in the stack's state directory, so relative plan filenames above
refer to that directory. The wrapper never applies automatically.

## Deploy Infisical on Lake

1. Apply the reviewed Tailscale plan above.
2. Build and deploy Lake and Nova using `scripts/deploy.py`. Lake runs the pinned
   Infisical, PostgreSQL 16 and Redis images. Nova provides private HTTPS; its
   existing DNS sync publishes `infisical.flaked.org` to Nova's Tailscale address.
3. Verify `https://infisical.flaked.org/api/status` from a tailnet member.
4. Open `https://infisical.flaked.org` and complete the first administrator and
   organization setup. Obtain `INSTANCE_SETUP_TOKEN` from the SOPS `backend_env`
   value with your existing SOPS identity. Keep the administrator account for recovery.

Bootstrap values in `secrets/infisical.json` are encrypted only to Luna and Lake.
SOPS writes separate backend and database environment files under `/run/secrets`;
plaintext never enters Nix evaluation or a derivation. Keep the encryption key
stable after initialization. Do not regenerate it during deployment or change
the PostgreSQL password by editing only its environment file.

PostgreSQL and Redis have no published ports. Infisical publishes TCP 8086 only
on Lake's Tailscale IPv4; Nova proxies it on its private HTTPS listener. Gateway
has no grant to Nova's private 443 listener or Lake's Infisical port.
Infisical handles authentication; this change does not configure Pocket ID SSO.

Data lives under `/var/lib/infisical/{postgres,redis}`. The retired host PostgreSQL
service stays disabled, and its data and retirement backups are untouched.

## Provision projects and identities

After setup, create a dedicated organization-level provisioning identity with
permission to manage projects and machine identities, and enable Universal Auth.
Supply its credentials at runtime:

```sh
export INFISICAL_AUTH_METHOD=universal
read -r INFISICAL_UNIVERSAL_AUTH_CLIENT_ID
read -r -s INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET
export INFISICAL_UNIVERSAL_AUTH_CLIENT_ID INFISICAL_UNIVERSAL_AUTH_CLIENT_SECRET
read -r TF_VAR_infisical_org_id
export TF_VAR_infisical_org_id
nix run .#infra-infisical -- plan -out=reviewed.tfplan
nix run .#infra-infisical -- apply reviewed.tfplan
```

This creates one `homelab-<host>` project and a `prod` environment for each of the
six hosts. Each application identity has no organization permissions and receives
the built-in `viewer` role only in its own project. Universal Auth tokens last
15 minutes, renewable up to an hour. Projects and identities have deletion
protection. The configuration creates no secret values or client secrets.

Issue each application's client secret separately and encrypt it in host-specific
SOPS storage when adopting that application. Keep bootstrap/recovery credentials
in SOPS. Existing services retain their current credentials until deliberately
migrated. Add tagged host-to-proxy grants with the relevant application's rollout.

Provider authentication comes from the environment, outside Nix. Do not add secret
resources or client-secret outputs without accounting for their presence in state.
This configuration manages metadata only.

## Backups and upgrades

The `infisical-backup` timer encrypts a custom-format `pg_dump` daily to Luna and
Lake's age recipients, retains 14 days under `/var/backups/infisical`, and serializes
overlapping backups. Infisical also takes a dump before starting, because its
entrypoint runs schema migrations. Failed backups prevent that startup.

These are local backups; copy the encrypted dumps off-host using your backup
system. Retain `secrets/infisical.json`, an age private key capable of decrypting
it, and the OpenTofu state with the dumps. Database ciphertext cannot be recovered
without Infisical's encryption key. Redis persistence is a queue/cache, not the
source of truth for stored secrets.

Before updating image digests in `../infisical-images.json`, take and verify a
backup. To restore, stop the application, restore a decrypted dump into a fresh
Infisical PostgreSQL database with `pg_restore`, restore the matching encryption
key, and start the matching application version. Do not roll an image back
against a database already migrated to an incompatible schema.

## Validation

```sh
nix build .#checks.x86_64-linux.infrastructure
nix run .#infra-tailscale -- validate
nix run .#infra-infisical -- validate
```

PR CI performs credential-free checks. Live plans and applies require operator
credentials and the actual service; CI never gets production credentials.
When updating providers, regenerate `locks/<stack>.hcl` with
`tofu providers lock -platform=linux_amd64 -platform=darwin_arm64` in an isolated
directory containing the new generated configuration, then review the lock diff.
