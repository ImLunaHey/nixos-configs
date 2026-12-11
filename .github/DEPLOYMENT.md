# Push deployments over Tailscale

`.github/workflows/deploy.yml` deploys committed `main` revisions from GitHub
Actions. A commit-pinned Tailscale action joins an ephemeral runner to the tailnet,
then SSH transfers the exact source snapshot for the target to build and activate.
Hosts do not poll GitHub or update inputs. Pull requests never receive deployment
credentials or trigger deployments.

The workflow is inactive until `TAILSCALE_DEPLOY_TARGETS` is configured. Complete
the [service retirement cutover](../docs/service-retirement.md) before enabling it.

1. Enrol each target in the existing tailnet. Home Linux servers retain their
   existing identities; Gateway needs the one-time setup in its README. Keep
   normal administrative SSH access for recovery.
2. Create a dedicated Tailscale OAuth client with `auth_keys` write access,
   restricted to `tag:github-deploy`. Set repository secrets
   `TAILSCALE_DEPLOY_CLIENT_ID` and `TAILSCALE_DEPLOY_CLIENT_SECRET`. Do not reuse
   the homelab's broader server-enrolment OAuth client.
3. Allow `tag:github-deploy` to reach deployment targets on TCP 22 only. Do not
   give this tag membership in `tag:server` or `tag:gateway`. Remove any existing
   broad grants that would also apply to CI. Configure tag ownership before
   creating the OAuth client. The action creates ephemeral nodes and its post
   action logs out, including after failed jobs.
4. Deploy `machines/gateway/deploy.pub` to targets before enabling the workflow.
   This dedicated key disables forwarding, PTYs, and user startup scripts, and
   limits source IPv4 addresses to `100.64.0.0/10`. The tailnet policy provides
   the narrower CI identity boundary. The key must not be reused outside CI.
   An identity that activates arbitrary Nix configurations is trusted with root.
5. Set `DEPLOY_SSH_PRIVATE_KEY` and `DEPLOY_SSH_KNOWN_HOSTS`. Pin independently
   verified host keys under each target's **Tailscale IPv4 address**, updating
   existing entries when the transport changes. Never discover trust with an
   unverified scan in CI. Each target needs noninteractive sudo for rebuilds.
6. Set `TAILSCALE_DEPLOY_TARGETS` to a JSON list, for example:

   ```json
   [{"host":"lake","target":"luna@100.94.132.48"}]
   ```

   Use only enrolled targets. CI rejects addresses outside the Tailscale IPv4
   range and requires the route to use `tailscale0`; it has no public fallback.
7. Run the workflow manually on `main` and check its result. Later pushes deploy
   the triggering revision. Remove retired VPN setup secrets and target variables
   from repository settings after the cutover is verified.

The job retains read-only repository permissions, pinned actions, strict SSH
host-key verification, and per-host concurrency. All remaining flake inputs are
pinned public sources. The Tailscale client version is pinned explicitly; update
that and the action commit deliberately.

For manual deployment or recovery, use `python3 scripts/deploy.py HOST` from a
clean checkout. `--target` selects an SSH address and `--build-only` builds without
activation. Gateway's public SSH address remains available for bootstrap/recovery;
CI never uses it. This configuration does not provision GitHub credentials or
change the hosted tailnet policy automatically.
