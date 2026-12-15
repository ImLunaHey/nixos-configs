# Tower

`nixosConfigurations.tower` is the headless x86_64 gaming-PC configuration.
It provides DHCP, key-only SSH for `luna`, passwordless sudo, Tailscale, Codex, T3 Code, and local GPU inference. The administrative public key is the same
checked-in key used by Gateway. Confirm that the installing client has its
corresponding private key before rebooting.

Tower imports `profiles/base.nix` directly: initial boot does not need SOPS,
OAuth credentials, NAS mounts, or existing homelab services. Automatic upgrades
are disabled. There is no desktop environment.

## Installation from the minimal ISO

Hardware detected during installation on 2026-11-22:

- AMD Ryzen 7 9700X, 8 cores / 16 threads; 32 GB installed RAM.
- NVIDIA GeForce RTX 5070 Ti, 16 GB VRAM; open NVIDIA kernel modules enabled.
- Realtek RTL8125 2.5 GbE, interface `enp7s0`; DHCP (installer: `10.0.0.161`).
- Kingston SNV3S1000G 1 TB, serial `50026B73846BED1F`.
- UEFI boot, 1 GiB FAT32 EFI partition mounted at `/boot`, remaining disk ext4
  mounted at `/`; zram swap. The previous `Games` partition was erased with
  explicit confirmation. Filesystem UUIDs are in `hardware-configuration.nix`.

For a future reinstall, regenerate the hardware configuration after formatting.

1. Boot the minimal ISO in UEFI mode and establish networking and SSH access.
2. Inspect CPU, RAM, GPU/VRAM, network interfaces, and disks again before erasing.
3. Confirm the SSD to erase by model, capacity, and serial. Partition only that
   disk and mount its root filesystem at `/mnt` and EFI system partition at
   `/mnt/boot`. No disk-erasure commands or device paths are preconfigured here.
4. Run `sudo nixos-generate-config --root /mnt` and replace
   `machines/tower/hardware-configuration.nix` with the generated
   `/mnt/etc/nixos/hardware-configuration.nix`. Confirm `system.stateVersion`
   against the installer release before the first installation.
5. Include all new files in the Git source used for the flake. Build and install
   with `sudo nixos-install --flake .#tower` from that checkout. The pinned
   private flake inputs may require access from the build machine.
6. Reboot and verify `ssh luna@<LAN-IP>`. Enrol with
   `sudo tailscale up --accept-dns=true`, then verify `ssh luna@tower`.
   Apply the telemetry and Nova DNS grants described below before enabling DNS.

Use this manual installation flow for the bootstrap; `scripts/install.sh`
assumes the older hosts' VPN and disk-provisioning setup.

## Installed system

First boot verified on 2026-11-22: NixOS 26.11, kernel 6.18.62,
NVIDIA driver 595.112.07 (16,303 MiB VRAM), Codex 0.167.0, T3 Code 0.1.7.
SSH is available at `luna@10.0.0.161` on the LAN; DHCP may change this address.
The initial configuration snapshot is `/etc/nixos/source` on Tower, so before
adopting the committed deployment workflow rebuild with:

```sh
sudo nixos-rebuild switch --flake /etc/nixos/source#tower
```

Tower is enrolled as `tag:server` at `100.75.169.97`
(`tower.tail3275e2.ts.net`). Initial enrolment used a single-use, short-lived
key generated through the homelab OAuth client. Only Tailscale's own node state
remains on Tower; no OAuth client secret or reusable auth key was installed.
State persists across reboots. After a reinstall, enrol the node again.

## Local screen and fleet monitoring

The 3440×1440 monitor opens a passive dark dashboard automatically. Tower,
Nova, Pulsar, and Comet occupy a 2×2 grid; Lake fills the right column. Offline
hosts are compact footer entries, with Gateway in a compact status row. No
keyboard, mouse, tabs, or rotation is needed. Cards show CPU/GPU/network history,
memory and system disk used/total, temperatures, disk activity, and uptime.
Online badges are green; card backgrounds stay neutral charcoal.
Graphs label the two-minute time window and percentage or throughput scale.
GPU memory has a dedicated used/total meter, with the memory type explicit.
The lower rows show disk free space, physical-device read/write rates and IOPS;
The memory headline remains used/total. Top-three CPU and RSS process lists
are always visible, with PID labels and five-second sampling. ZFS ARC is shown
separately as kernel cache alongside available RAM and swap; process RSS totals
are not added together or subtracted from the memory headline. Low disk space, ZFS drive state, errors and high
drive activity use restrained status colours, with a rebuild progress bar.

The implementation lives in [ImLunaHey/fleet-monitor](https://github.com/ImLunaHey/fleet-monitor),
pinned to v0.6.0 by this repository's flake lock. Nix downloads the published
collector binaries and single-file HTML with fixed hashes; host rebuilds do not
compile the dashboard or collector. Its public NixOS module supplies the Go
agent, React/Tailwind dashboard, TanStack Query polling, TanStack Table storage
tables, and optional Cage/Chromium kiosk. This repository contains only host
configuration and source-specific firewall policy.

Tower uses `services.fleet-monitor.mode = "dashboard"`; other machines use
agent mode. The upstream module is imported by each NixOS/nix-darwin configuration,
including Gateway's independent flake. Tower's display settings are in
`machines/tower/display.nix`. Change frontend components and collector code in
the upstream repository, run its Go/component tests and Nix package builds,
push, then update the pinned `fleet-monitor` input here before deploying.

`fleet-monitor.service` on Tower serves the dashboard at `http://10.0.0.161:8099/`
and polls Tailscale MagicDNS endpoints with independent timeouts. Its QR code opens
that address on phones and tablets, with responsive cards and scrollable ZFS
tables. It binds IPv4 interfaces but accepts only loopback and `10.0.0.0/24`
clients; TCP 8099 is opened only on `enp7s0`. Reserve Tower’s DHCP address so
the QR link remains valid. No WAN forwarding is configured.

Telemetry peer names live in `infrastructure/tailscale.nix`. Tower polls all five
agents directly, including Gateway; Lake no longer proxies Gateway. Comet's
current MagicDNS name is `lunas-macbook-pro-2.tail3275e2.ts.net`. LAN address changes
do not affect polling. Update the inventory if a tailnet device is renamed.

Agents bind IPv4 wildcard so they can start before Tailscale connects. Their
application allowlists accept only loopback and Tower's persistent Tailscale IPv4
(`100.75.169.97`), and Linux telemetry firewall rules allow that source on
`tailscale0`. There is no separate API key. Re-enrolling Tower requires updating
the source allowlists and tailnet policy; these addresses are not DHCP leases.

Tower enables Tailscale DNS declaratively. The tailnet uses Nova as its global
resolver, so Tower needs **both** the telemetry and DNS grants in
`infrastructure/telemetry-grants.json`. The full Nix policy imports that fragment;
use `infrastructure/provisioning/README.md` to import and plan it with OpenTofu.
The fragment also tests that Tower cannot reach unrelated server ports.

The UI shows NVIDIA dedicated VRAM, AMD reserved UMA, and Apple shared-memory
usage separately. Intel i915 utilization works with CAP_PERFMON; shared-memory
usage is explicitly unavailable. Both Macs expose SMC CPU/GPU temperatures;
Comet shows battery charge/charging state. Mac disk activity resolves APFS to
the physical SSD. CPU/GPU percentage-axis labels are intentionally smaller than
main values; all graphs label the two-minute time window.

Lake supplies short labels for its WTR MAX fan channels so the kiosk can show
CPU (2), Base (3) and HDD (5) beside Online without a mouse. The mapping is
inferred from controller readings and the [WTR MAX community mapping](https://github.com/phyrexia/wtr-max-fans#limitations).
Lake omits channel 4 because it has no usable speed signal. The other channels
continue to report zero if they stop. Fleet Monitor v0.6.0 ignores the label
fields and displays just the speeds until the dashboard is upgraded.

Lake's ZFS panel reports scan/pool health, raw used/total, physical drive slots,
capacity, temperatures, read/write rates, IOPS, busy time and errors. The old and
new replacement members share a physical slot. Drive temperatures come from the
existing SMART sensor service. Dataset totals include currently available
shared space; no storage configuration is changed.

Macs currently run a per-user LaunchAgent, originally installed with
`fleet-monitor/scripts/install-macos-agent.sh`. The old bootstrap plist was
moved out of LaunchAgents; the new label is `org.fleet-monitor.agent`.
Use the hash-verified v0.6.0 Darwin release binary and set `METRICS_PROCESSES=1`
when running that installer, with `METRICS_BIND=0.0.0.0` and
`METRICS_ALLOWED_CLIENTS=100.75.169.97,127.0.0.1`. Keep those values in the active
`~/Library/LaunchAgents/org.fleet-monitor.agent.plist` when updating an existing
installation, then reload the LaunchAgent. The declarative NixOS and Darwin agents use
`services.fleet-monitor.processes.enable = true`. Updating the Nix input alone
does not update the Macs' standalone LaunchAgents.
Before adopting the nix-darwin-managed agent, remove the standalone plist to
avoid duplicate labels. The nix-darwin module was evaluated independently;
all flake inputs now use pinned public sources.

`cage-tty1.service` runs Chromium as `fleet-monitor-kiosk`. Software rendering
preserves GPU memory for inference. The screen stays awake and restarts if
closed. Use Ctrl+Alt+F2 for a login console and Alt+F1 to return.

## Coding access

T3 starts as `luna` with `~/code` as its working directory and `~/.t3` as its
state directory. It shares `luna`'s Codex configuration and credentials.
The package versions match the repo's pinned Lake tooling.

- T3 accepts private-network connections on port 3773 through the LAN and
  Tailscale interfaces. Client pairing is required.
- Open `http://10.0.0.161:3773` on the LAN or `http://100.75.169.97:3773`
  from an enrolled device. Pair your browser
  or T3 client using `ssh -t luna@tower t3 pair`; keep its short-lived
  pairing token out of chat and repository files.
- Without VPN access, use `ssh -L 3773:127.0.0.1:3773 luna@10.0.0.161` and
  connect through local port 3773.
- The `NixOS configs` workspace is at `~/code/nixos-configs`, checked out on
  the installation PR branch.
- Inspect health with `systemctl status t3code` and `journalctl -u t3code`.
- Codex defaults to the local `tower` provider, with no cloud API credentials.
  Run `codex` as `luna` in a project directory.
- T3 seeds its default model and Codex provider settings on first start only;
  subsequent UI preferences are preserved. Its provider probe reports `ready`.
- System-wide Codex defaults and the model catalog are managed in `codex.nix`.
  User-level overrides in `~/.codex/config.toml` take precedence.
- Once installed and these changes are committed, deploy with
  `python3 scripts/deploy.py tower --target luna@<LAN-IP>` until the VPN name works.

## Local inference

`inkling.service` runs **AtomicChat/Inkling-2-Mini-Uncensored-GGUF**, the
abliterated variant of [Inkling 2 Mini](https://thinkingmachines.ai/news/inkling-2-mini/),
in the `AD-IQ3_S` quantization. The 13.34 GB model is pinned to Hugging Face
revision `40886ab636cabb4decf4998224f790b462ab048e` and verified by SHA-256.
The upstream llama.cpp `b12633` CUDA 12.8 binaries and runtime are also
hash-pinned and patched for NixOS in `packages/llama-cpp-cuda`.

- Model ID: `inkling-2-mini-abliterated`.
- OpenAI-compatible base URLs: `http://10.0.0.161:8080/v1` (LAN) or
  `http://100.75.169.97:8080/v1` (Tailscale).
- Supports `/v1/chat/completions` and `/v1/responses`, including tool calls.
- 32,768-token context, Q8 KV cache, one concurrent slot, all layers on GPU.
  Observed GPU memory use after testing: 14,118 MiB of 16,303 MiB. Long requests queue behind the active request.
- Text only: no vision projector is installed, and Codex advertises text input.
- Access is restricted by the firewall to the LAN interface and Tailscale;
  the inference endpoint does not require an API key. No router port forwards
  or public ingress were added.
- Health: `curl http://127.0.0.1:8080/health` on Tower.
- Logs: `journalctl -u inkling`; GPU status: `nvidia-smi`.

Validation on 2026-11-22: both API routes returned valid output; a forced
function call produced the expected JSON arguments; Codex inspected a small
JavaScript fixture, fixed its incorrect initial accumulator, and executed
its unchanged Node assertions successfully. T3 discovered this model as its
only Codex model and reported the provider ready. These are smoke tests,
not a benchmark or a guarantee of model quality on larger coding tasks.
