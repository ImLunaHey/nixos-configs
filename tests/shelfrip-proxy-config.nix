let
  flake = builtins.getFlake (toString ../.);
  lake = flake.nixosConfigurations.lake.config;
  nova = flake.nixosConfigurations.nova.config;
  peers = (import ../infrastructure/netbird-access.nix).peers;
  start = lake.systemd.services.shelfrip-proxy.serviceConfig.ExecStart;
in {
  lakeCaddyEnabled = lake.services.caddy.enable;
  lakeCloudflareSecret = lake.sops.secrets ? cloudflare_api_token;
  origin = lake.systemd.services.shelfrip.environment.SHELFRIP_EXTERNAL_ORIGIN;
  relayConfig = builtins.head (builtins.match ".* --config ([^ ]+) --adapter.*" start);
  novaVhost = nova.services.caddy.virtualHosts."shelfrip.flaked.org".extraConfig;
  cloudflareAddress = nova.services.cloudflare-dns.ip;
  privateDNS = (import ../infrastructure/netbird-dns.nix).services;
  lakeAddress = peers.lake.ip;
  novaAddress = peers.nova.ip;
}
