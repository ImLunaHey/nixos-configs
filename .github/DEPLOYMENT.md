# Push deployments over Tailscale

`.github/workflows/deploy.yml` deploys committed `main` revisions from GitHub
Actions. A commit-pinned Tailscale action joins an ephemeral runner to the tailnet,
then SSH transfers the exact source snapshot for the target to build and activate.
Hosts do not poll GitHub or update inputs. Pull requests never receive deployment
credentials or trigger deployments.

The workflow is inactive until `TAILSCALE_DEPLOY_TARGETS` is configured. The
reviewed inventory in `infrastructure/deployment-targets.json` currently permits
Tower, Lake, Nova and Gateway as `luna` at their exact Tailscale IPv4 addresses.
The policy and workflow validator consume this same inventory. Comet and Pulsar
remain manual deployment targets; they are not granted to the CI tag.

Complete the [service retirement cutover](../docs/service-retirement.md) before
enabling it. Keep the target variable unset during the initial policy/key setup.

1. Enrol each target in the existing tailnet. Home Linux servers retain their
   existing identities; Gateway needs the one-time setup in its README. Keep
   normal administrative SSH access for recovery.
2. Import, review and apply `infrastructure/tailnet-policy.nix` using the
   [provisioning instructions](../infrastructure/provisioning/README.md). It defines
   `tag:github-deploy`, owned by Luna's operator group, with TCP 22 access only to
   the reviewed inventory. Configure tag ownership before creating the OAuth
   client in step 3. Do not add `tag:server` or `tag:gateway` to that client or
   runner. The action creates ephemeral nodes and its post action logs out,
   including after failed jobs. The runner rejects tailnet DNS and advertised
   subnet routes: it keeps GitHub's resolver and addresses deployment peers
   directly, without needing a DNS grant to Nova.
3. Create a dedicated Tailscale OAuth client with `auth_keys` write access,
   restricted to `tag:github-deploy`. Set repository secrets
   `TAILSCALE_DEPLOY_CLIENT_ID` and `TAILSCALE_DEPLOY_CLIENT_SECRET`. Do not reuse
   the homelab's broader server-enrolment OAuth client.
4. Deploy `machines/gateway/deploy.pub` to targets before enabling the workflow.
   This dedicated key disables forwarding, PTYs, and user startup scripts, and
   limits source IPv4 addresses to `100.64.0.0/10`. The tailnet policy provides
   the narrower CI identity boundary. The key must not be reused outside CI.
   An identity that activates arbitrary Nix configurations is trusted with root.
   The key is declared for all four Linux targets, including Tower. Apply Tower's
   configuration once via your existing administrative SSH access **before**
   enabling CI: an absent deployment key cannot install itself. Verify the key on
   each host; no PTY or interactive sudo is available to the GitHub runner.
5. Set `DEPLOY_SSH_PRIVATE_KEY` and `DEPLOY_SSH_KNOWN_HOSTS`. Pin independently
   verified host keys under each target's **Tailscale IPv4 address**, updating
   existing entries when the transport changes. Never discover trust with an
   unverified scan in CI. Each target needs noninteractive sudo for rebuilds.
6. Set `TAILSCALE_DEPLOY_TARGETS` to a JSON list, for example:

   ```json
   [{"host":"lake","target":"luna@100.94.132.48"}]
   ```

   Select a subset of the reviewed inventory. CI validates the exact host, user
   and address before joining Tailscale or loading its SSH key, then requires the
   route to use `tailscale0`. Unknown hosts, wrong host/address pairs, different
   usernames, DNS names, LAN/public addresses and Macs are rejected. There is no
   public fallback. Changing the GitHub variable alone cannot expand access;
   onboard new hosts in the inventory, policy tests and key configuration first.
7. Run the workflow manually on `main` and check its result. Later pushes deploy
   the triggering revision. Remove retired VPN setup secrets and target variables
   from repository settings after the cutover is verified.

The GitHub deployment identity only enrols tagged runners; it has no permission
to edit the tailnet policy. Applying the policy remains a separate operator task.
Keep the runner's bootstrap credentials in GitHub Secrets and any future OpenBao
seal/bootstrap material in SOPS, so deployments can repair the secrets service
without depending on it being available.

The job retains read-only repository permissions, pinned actions, strict SSH
host-key verification, and per-host concurrency. All remaining flake inputs are
pinned public sources. The Tailscale client version is pinned explicitly; update
that and the action commit deliberately.

For manual deployment or recovery, use `python3 scripts/deploy.py HOST` from a
clean checkout. `--target` selects an SSH address and `--build-only` builds without
activation. Gateway's public SSH address remains available for bootstrap/recovery;
CI never uses it. This configuration does not provision GitHub credentials or
change the hosted tailnet policy automatically.
