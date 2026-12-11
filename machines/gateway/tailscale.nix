{ ... }:
{
  # Enrol once as tag:gateway before switching the public media backends.
  # Persistent node credentials live in /var/lib/tailscale, outside the store.
  services.tailscale = {
    enable = true;
    useRoutingFeatures = "client";
    extraSetFlags = [ "--accept-dns=false" ];
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 22 ];
}
