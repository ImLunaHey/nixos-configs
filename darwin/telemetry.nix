{ config, ... }:
let
  name = config.networking.hostName;
  peers = import ../infrastructure/tailscale.nix;
in {
  services.fleet-monitor = {
    enable = true;
    processes.enable = true;
    mode = "agent";
    inherit name;
    interface = if name == "pulsar" then "en1" else "en0";
    # Start even before Tailscale connects, and survive LAN address changes.
    # The agent rejects every remote source except Tower's tailnet address.
    listenAddress = "0.0.0.0";
    allowedClients = [ peers.tower "127.0.0.1" ];
  };
}
