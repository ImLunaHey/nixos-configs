{ ... }:
{
  # Independent of OpenBao: policy/deployment must work during secrets recovery.
  sops.secrets.tailscale-policy = {
    sopsFile = ../../secrets/tailscale-policy.json;
    format = "json";
    key = "environment";
    mode = "0400";
  };
  # The authoritative state survives ephemeral GitHub runners and host rebuilds.
  systemd.tmpfiles.rules = [
    "d /var/lib/nixos-configs 0700 root root -"
    "d /var/lib/nixos-configs/provisioning 0700 root root -"
    "d /var/lib/nixos-configs/provisioning/tailscale 0700 root root -"
  ];
}
