# Service networking

Private services use the existing Tailscale network. `tailscale.nix` records
Lake and Nova's persistent IPv4 addresses. Nova's Cloudflare DNS sync publishes
private service names to Nova's Tailscale address; the public home, Jellyfin,
and RomM names point to Gateway. No custom VPN DNS zones are required.

Gateway joins as `tag:gateway` and reaches only Nova TCP 9443/9444. Tower polls
all fleet agents directly over TCP 8099 using the MagicDNS names in `tailscale.nix`.
Tower also needs TCP/UDP 53 to Nova, the tailnet DNS resolver. The complete policy
is defined in `tailnet-policy.nix`, which imports `telemetry-grants.json`.
It denies unlisted connections: administrative services and existing preview ports
are limited to Luna, guests receive only DNS/Jellyfin access, and server-to-server
traffic has explicit ports. Public Funnel capability is removed; see the cutover
steps below to preserve Lake's port 8443 preview as private Serve.
Use [Nix-managed provisioning](provisioning/README.md) to import, plan and apply
it with Terranix/OpenTofu; do not apply the telemetry fragment as a full policy.
See [Tower setup](../machines/tower/README.md) and [Gateway setup](../machines/gateway/README.md).
CI setup and its separate tag are in [deployment instructions](../.github/DEPLOYMENT.md).

Infisical runs on Lake with separate PostgreSQL/Redis data, encrypted bootstrap
credentials and database backups. Nova serves `infisical.flaked.org` privately.
Its projects, environments and machine identities are also defined through
[Nix-managed provisioning](provisioning/README.md).

# Jellyfin upgrade and Pocket ID

Nova pins Jellyfin **12.4** by container digest in `machines/nova/jellyfin.nix`.
`packages/jellyfin-plugins` pins compatible plugin releases and builds four
small compatibility ports from upstream source: brrr.now, Cinema Mode,
SkinManager and ListenBrainz. The patches update .NET/Jellyfin dependencies;
source archives and all NuGet packages are hash-locked. ListenBrainz's settings
JavaScript is bundled from its TypeScript source during the Nix build.

The SSO plugin is the maintained Buco7854 fork, **5.0.0.3**, for Jellyfin 12.
The Pocket ID client uses:

- Name: `Jellyfin`, confidential, with PKCE enabled.
- Callback: `https://jellyfin.flaked.org/sso/OID/redirect/pocketid`
- Allowed group: `jellyfin-users`.
- Launch URL: `https://jellyfin.flaked.org/sso/OID/start/pocketid`.
- Jellyfin provider: `pocketid`, issuer `https://id.flaked.org`.
- Identity claim: `sub`, linked to the existing Jellyfin user, so changing a
  Pocket ID display name does not create a new Jellyfin account.
- Authorization/role synchronization disabled; existing Jellyfin permissions
  remain authoritative. New viewers receive explicit library permissions.

The client secret is stored in Jellyfin's private plugin configuration, not in
Git or the Nix store. The configuration directory is restricted to the remapped
container user and root. Administrator API keys used for initial setup are not
needed for subsequent logins. Additional users must be allowed in Pocket ID;
link their existing Jellyfin accounts at `/SSOViews/linking` before using SSO
to preserve their library history. The login page offers **Sign in with Pocket
ID** on a forest-themed page, with its Unsplash image served locally. Password
authentication and password recovery endpoints return 403 at both Caddy
listeners; hiding the forms is only presentation. Existing sessions continue
to work. Native clients use Jellyfin Quick Connect authorized from a Pocket ID
session; no generic authentication proxy intercepts their API requests.

The public route is Gateway HTTPS → Nova’s Tailscale TCP 9443 listener, with
upstream certificate verification for `jellyfin.flaked.org`. The required Tailscale policy permits
only that backend port and RomM's dedicated TCP/9444 port from Gateway. Private devices use Nova TCP 443 directly.
The backend remains bound to host loopback. Nova does not trust forwarded addresses from arbitrary tailnet peers; public
requests are attributed to Gateway. Jellyfin trusts loopback plus the exact
Docker bridge gateway. Local administrator recovery remains possible over SSH.

The family accounts are linked by stable Pocket ID subjects. Hannah has only
Movies and Shows, no administrator, deletion, download, Live TV or other-user
control rights. Rachel retains her existing account and library history. Both
belong to `jellyfin-users`, `home-users` and `romm-users`, which grant no VPN access. Passkey
onboarding uses private, expiring one-time links; credentials are never stored
in this repository.

## Backup and rollback

Jellyfin 12 rewrites the database. A system-generation rollback alone is not a
safe downgrade. `install-jellyfin-plugins.py` runs while the container is stopped
and saves `config` and `cache` before changing the pinned plugin bundle. It
preserves plugin configurations and archives superseded binaries. Backups live
in root-only `/var/backups/jellyfin/before-plugin-change-*/state.tar` directories.
Unchanged bundles do not create another backup. Plugin auto-updates are disabled
for the pinned plugins; update the Nix pins instead.

The initial stopped-server backup is
`/var/backups/jellyfin/pre-12.4-20261108/state.tar`, with a verified SHA-256 file,
the previous image digest, and the previous NixOS system path alongside it.
Before the live upgrade, the database migration was exercised on an isolated
copy using `--mode MigrateSystem`, with third-party binaries removed.

To roll back, stop `docker-jellyfin`, preserve the failed state in another
directory, restore **both** `config` and `cache` from the chosen pre-upgrade tar
with numeric ownership preserved, then activate the recorded old NixOS system.
That system must use the old Jellyfin image and must not run the new plugin
installer against restored data. The old image digest is
`jellyfin/jellyfin@sha256:333b647716631443a43c7fabac4b0c46b4e2f036bad19547e00958f10f721b85`.
Keep the backup until accounts, watched items, playback and client logins have
been verified. Run a full library scan after upgrading, as required by Jellyfin
12; the first scan can take longer than normal.

Deployment validation on 2026-11-08: Nova reports 12.4.0, all 11 third-party
plugins are active, all three user IDs and policies are unchanged, and an HTTPS
media range request returned 206. The full library scan
completed successfully. A watched alternate edition of `Selfie` S01E01 was
consolidated into the episode's media sources, retaining its watched state.
Pocket ID accepted the pushed authorization request. The user confirmed that a
private-window passkey login opens the existing `luna` account and library.

References: [Jellyfin 12 upgrade guidance](https://jellyfin.org/posts/jellyfin-release-12.0/)
and [maintained SSO plugin](https://github.com/Buco7854/jellyfin-plugin-sso).


# November 2026 service rollout

This section records the historical rollout. Gilbert and Void were permanently
retired in December 2026; all current shared storage is served by Lake.

Service images use release tags plus manifest digests (Lancache publishes no
release tags, so its reference is digest-only). Nix and development-tool inputs
are locked. MariaDB stays on its current LTS line, 12.3.3; Immich's PostgreSQL
14/VectorChord image remains the one recommended by Immich 3.3.6. Do not combine
this application upgrade with an unplanned database-major upgrade.

Stopped-state backups and logical dumps are retained under
`/var/backups/service-updates-20261108` on Nova, Lake and Gateway. The final
Nova checkpoint immediately before activation is
`/var/backups/service-updates-final-20261108`, paired with Void snapshot
`storage/photos@before-final-service-updates-20261108`; prefer this pair for
rollback. It includes stopped container state and logical database dumps.
Rehearsals use isolated copies under `/var/tmp/service-upgrade-test-20261108`
and a Docker network with no external connectivity. Never restore those test
databases over production or delete an overlay's mountpoint while mounted.

Rollback after an application migration requires stopping the affected services,
restoring their matching pre-upgrade state, and selecting the corresponding
pinned images. Switching only the Nix generation does not undo database changes.
The original MariaDB backup predates a directory-ownership repair: its data
folder must be owned by remapped uid/gid 100999. A stale `tc.log` left after its
confirmed clean shutdown was archived separately, not discarded without review.

RustFS 1.0.4 uses remapped uid/gid 110001 and `/logs`. The container pre-start
step reconciles ownership recursively, including existing objects. Container
volume ownership is declared once in `containers.nix`; duplicate tmpfiles
entries previously conflicted with these declarations. Its alpha-era usage index
requires a one-time rebuild after upgrading. The rehearsed authenticated admin
request is `POST /rustfs/admin/v3/scanner/usage-state/reset` with
`{"mode":"full-rebuild"}`. Sign it using S3 SigV4 with the existing credentials;
never put them in Git or logs. This rebuilds usage accounting, not stored
objects. Confirm healthy scanner status and S3 object access afterwards. Do not
run a reset on every service start.

Watchstate requires an intermediate migration before 1.10.11 if its database
reports that its migration state is inside a squashed range. With the production
service stopped and its configuration backed up, run the following immutable
intermediate image against `/var/lib/watchstate/config:/config` with `--user 0:0`,
`--network none`, `-e DISABLE_CRON=1`, and no published ports. Pass
`/opt/bin/console db:migrations --list` as its command so the entrypoint applies
migrations and exits cleanly:

`ghcr.io/arabcoders/watchstate:v1.10.3@sha256:e26aef6772ad3a1a83e26cd5fb56c9798ab2c04de4d88806e4d76e8955eaac89`

Wait for a successful exit and the applied migration list, remove the temporary
container, then start the pinned 1.10.11 service. Rehearse the
same sequence on a separate copy first. Never expose the intermediate version
or reset the database to bypass the migration guard.

Caddy's public gateway explicitly sends `Host: jellyfin.flaked.org` to Nova's
TLS upstream; setting TLS SNI alone does not preserve the HTTP virtual host.
Nova declares the hostname's DNS-01 certificate policy only on the standard
HTTPS listener. Its dedicated port 9443 reuses that certificate.

Uptime Kuma 1→2 aggregates existing heartbeat history in the background. Its
HTTP health check can pass while this is still running. Wait for the log entry
`Aggregate Table Migration Completed` and verify the monitor/account counts;
do not interrupt that migration merely because deployment has returned.

Void's 2026-11-08 interruption was caused by fstab mount units racing native ZFS
mounting. A failed required mount isolated emergency mode and stopped networking.
The fix declares the parent filesystem and sets `canmount=noauto` for all seven
systemd-managed datasets. A pre-mount service reconciles properties after pool
import; a separate service applies permissions only after the shared datasets
are mounted. The import oneshot is not restarted during a live deployment:
stopping it would also stop its dependent mounts. Import changes take effect at
the next boot. Recovery also remounted Nova's NFS paths and restarted consumers to
remove stale handles. Check actual media files, not just directory existence.

Pulsar is deferred, with Darwin inputs unchanged. Gilbert is powered off; its
base image and local image recipe are pinned, but its legacy apt/pip installation
steps are not fully reproducible and have not been rebuilt or deployed.

### Public landing page

`https://flaked.org` serves the buildless static files in `machines/gateway/site`
from Gateway's Caddy. It offers Pocket ID sign-in and generic invitation
guidance; service links and TV help appear only after authentication. Do not add account names, invitation URLs,
private service links, or credentials to this public directory. There are no
scripts, analytics, remote fonts, or third-party asset requests. The locally
served forest image is the same Luca Bravo photograph credited in
`jellyfin-assets/README.md`.

Nova's existing Cloudflare DNS sync manages the apex A record through
`services.cloudflare-dns.recordIPs`; explicit records do not require a local
Caddy listener. Gateway independently serves HTTPS and manages its certificate.
The public page grants no access to the services.

### Authenticated home and RomM

The public root is a sign-in page. `/services` and `/services/` require an
OAuth2 Proxy session for the Pocket ID `home-users` group. The service document
lives outside the public file-server root, and responses are not cached. The
session cookie is Secure, HttpOnly, host-only, and uses SameSite=Lax. Authorization
Code + PKCE and nonce validation are enabled. Pocket ID group membership is the
access boundary; administrator-provisioned account emails are not used as an
allowlist and are not required to have an email-verification flag.

Provision the restricted `flaked home` OIDC client with callback
`https://flaked.org/oauth2/callback`. Its client ID, secret and a random 32-byte
base64 cookie secret belong in root-only `/var/lib/flaked-home/oauth2.env` as
`OAUTH2_PROXY_CLIENT_ID`, `OAUTH2_PROXY_CLIENT_SECRET`, and
`OAUTH2_PROXY_COOKIE_SECRET`. Back up this file with Gateway's other secrets;
never commit it. Signing out of home clears only the home session, not sessions
at Pocket ID or linked applications.

RomM uses a separate Pocket ID client restricted to `romm-users`, with callback
`https://romm.flaked.org/api/oauth/openid`. Credentials are encrypted in the
SOPS `romm_oidc_env` secret. `romm-admins` contains only the administrator;
`romm-users` maps everyone else to the ordinary User role and the default Viewer
permission group. Check the existing administrator's email before first login
so RomM links the existing account. Public registration is not granted: only
members of the restricted OIDC client can auto-provision an account. Local
administrator login remains available while end-to-end OIDC is being verified.

RomM 5.4.1 requires `email_verified=true` from Pocket ID. Configure outgoing
SMTP and enable optional email verification in Pocket ID, then have each user
verify their own address before signing into RomM (Resend is configured below). An unverified account is
rejected even when its group membership is correct. Do not enable the global
`emailsVerified` override merely to bypass this requirement: users can edit
their email addresses, and RomM initially matches existing accounts by email.
The home page accepts administrator-provisioned group members without this
verification, so successful home sign-in does not prove RomM sign-in works.

Gateway reaches RomM through Nova's dedicated Tailscale TCP/9444 listener. This
shares the certificate from Nova's existing private RomM vhost; no other private
web services are exposed by that listener. The required tailnet ingress policy permits
only TCP/9443 (Jellyfin) and TCP/9444 (RomM). The public RomM DNS record points at
Gateway, while Tailscale devices can still use Nova directly.

Run `python3 scripts/check-home-access.py` after deploying home authentication.
This checks that direct paths, forged cookies and identity headers cannot expose
the services page, and that sign-in uses Pocket ID with PKCE, state and nonce.
A real passkey sign-in is still required to confirm the authenticated flow.

### Pocket ID email through Resend

Resend sends from `no-reply@flaked.org` in `eu-west-1`. The four verification
records are declared in `resend-dns.nix` and applied by Nova's Cloudflare sync.
Static records are added when absent, left alone when their values match, and
updated only when owned by `nixos:static`; conflicting unmanaged or multiple
records fail closed. No records are deleted. Receiving mail is not enabled in
Resend. Open/click tracking is disabled, and recipient TLS is enforced.

Pocket ID's application configuration uses `smtp.resend.com`, port `465`, TLS,
username `resend`, sender `no-reply@flaked.org`, and certificate verification.
The SMTP password is a Resend `sending_access` key restricted to `flaked.org`.
It lives in Pocket ID's private application state, alongside the existing OIDC
configuration; back up Pocket ID's data and encryption key together. SMTP
settings are managed through its admin API/UI. Environment overrides require
replacing the entire UI configuration, so do not add isolated SMTP environment
variables and assume they take effect.

Email verification is **optional** at Pocket ID so existing applications remain
available, and `emailsVerified` remains false. Each user opens Pocket ID's
**My Account**, selects **Send email**, follows their verification link, then
starts a fresh RomM login. RomM still requires actual verification; home and
Jellyfin access do not assert that a user's email has been verified. The temporary
Full access Resend setup key is not installed on a host and can be revoked after
setup; keep the separately created `pocket-id-flaked-smtp` sending key.

### RomM library layout

Lake's games share stores platform directories directly at its root (for
example `gba/`), with firmware under `bios/<platform>/`. RomM 5.4's default
`roms/{platform}/{game}` does not match that layout and causes game downloads
to return 404 even while the catalog and covers load normally. Nova's RomM
pre-start sets `filesystem.structure.default` to `{platform}/{game}` and
`firmware` to `bios/{platform}`, preserving other configuration values and
backing up the original file under `/var/backups/romm/`. No game files are moved
and existing catalog IDs, saves and account data remain in place.

The existing RomM catalog also contained the old `roms/` prefix in `roms.fs_path`
and `rom_files.file_path`. On 2026-11-09 all 31 game entries and 31 file entries
were checked against the real files (including file sizes), then repaired in a
transaction without changing their IDs. The database and original paths were
saved in `/var/backups/romm/path-repair-20261109/` before updating them.

### Public service outage page

Gateway serves `machines/gateway/errors/unavailable.html` for browser GET/HEAD
requests that accept HTML when a public service returns 502, 503 or 504, or
when Caddy cannot reach its upstream. The self-contained page needs no working
backend, external assets or JavaScript. It retains the original error status,
is not cached, and contains no internal service details. Upstream API/POST
responses pass through unchanged; 401/403/404 errors are not replaced.

`error-pages.nix` supplies the shared handlers for home, Pocket ID,
Jellyfin and RomM. `scripts/check-gateway-error-pages.py` tests rendered handlers
using an isolated loopback listener and fake upstream, covering backend errors,
connection failures, API/POST responses and authentication errors. Pass the
Caddy binary plus files containing the evaluated `handlers` and `proxy` strings
using `--caddy`, `--handlers` and `--proxy`. It stops its test servers on exit.
