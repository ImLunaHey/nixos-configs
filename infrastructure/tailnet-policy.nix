let
  peers = import ./tailscale.nix;
  telemetry = builtins.fromJSON (builtins.readFile ./telemetry-grants.json);
  luna = "ImLunaHey@github";
  rachel = "rachel.burman@gmail.com";
  fleet = with peers; [ tower lake nova gateway pulsar comet ];
  previewPorts = import ./lake-preview-ports.nix;
  deploymentTargets = builtins.fromJSON (builtins.readFile ./deployment-targets.json);
  deploymentAddresses = builtins.attrValues deploymentTargets;
in
# CI and the policy share an inventory; never let it drift from fleet addresses.
assert builtins.all (host: deploymentTargets.${host} == peers.${host}) (builtins.attrNames deploymentTargets);
{
  # Default deny: each grant names its callers, destination and protocol/port.
  groups."group:operators" = [ luna ];
  hosts = { inherit (peers) tower lake nova gateway pulsar comet; };
  grants = telemetry.grants ++ [
    # User devices use Pi-hole; Tower's DNS grant is in the telemetry fragment.
    # Lake, Nova and Gateway use their LAN/provider resolvers (accept-dns=false).
    { src = [ "group:operators" rachel ]; dst = [ peers.nova ]; ip = [ "tcp:53" "udp:53" ]; }

    # Key-authenticated OpenSSH for administration and manual deployments.
    { src = [ "group:operators" ]; dst = fleet; ip = [ "tcp:22" ]; }
    # Authenticated SMB shares, including Time Machine, on Lake.
    { src = [ "group:operators" ]; dst = [ peers.lake ]; ip = [ "tcp:445" ]; }
    # Ephemeral GitHub runners get only SSH to reviewed NixOS deployment targets.
    { src = [ "tag:github-deploy" ]; dst = deploymentAddresses; ip = [ "tcp:22" ]; }
    # Private Caddy applications and HTTP -> HTTPS redirects.
    { src = [ "group:operators" ]; dst = [ peers.nova ]; ip = [ "tcp:80" "tcp:443" ]; }
    # OBS Blade/WebSocket and the headless OBS desktop.
    { src = [ "group:operators" ]; dst = [ peers.nova ]; ip = [ "tcp:4455" "tcp:5900" ]; }
    # T3 clients and Tower's inference API.
    { src = [ "group:operators" ]; dst = [ peers.tower peers.lake ]; ip = [ "tcp:3773" ]; }
    { src = [ "group:operators" ]; dst = [ peers.tower ]; ip = [ "tcp:8080" ]; }
    # Existing private previews, including Tower's Serve frontend.
    { src = [ "group:operators" ]; dst = [ peers.tower ]; ip = [ "tcp:443" ]; }
    { src = [ "group:operators" ]; dst = [ peers.lake ]; ip = map (port: "tcp:${toString port}") previewPorts; }

    # Only configured cache clients, not every server or user device.
    { src = with peers; [ nova pulsar comet ]; dst = [ peers.lake ]; ip = [ "tcp:5000" ]; }
    # Public Gateway can reach only the dedicated media proxy listeners.
    { src = [ "tag:gateway" ]; dst = [ peers.nova ]; ip = [ "tcp:9443" "tcp:9444" ]; }
    { src = [ peers.nova ]; dst = [ peers.lake ]; ip = [ "tcp:8787" ]; }
    # Shared Jellyfin uses its authenticated TLS proxy, never the raw backend.
    { src = [ rachel ]; dst = [ peers.nova ]; ip = [ "tcp:9443" ]; }
    # Home Assistant on Lake.
    { src = [ "group:operators" ]; dst = [ peers.lake ]; ip = [ "tcp:8124" ]; }
  ];
  # These machines use OpenSSH, not Tailscale SSH. No implicit self/root access.
  ssh = [];
  tagOwners = {
    "tag:github-deploy" = [ "group:operators" ];
    "tag:gateway" = [ "group:operators" ];
    "tag:server" = [ "group:operators" ];
    # Retain the existing device tag during adoption, without Funnel capability.
    "tag:factory-funnel" = [ "group:operators" ];
  };
  # Previews are private. No member or server may publish a public Funnel.
  nodeAttrs = [];
  tests = telemetry.tests ++ [
    {
      src = "tag:github-deploy";
      accept = map (address: "${address}:22") deploymentAddresses;
      deny = [ "${peers.comet}:22" "${peers.pulsar}:22" ] ++
        builtins.concatMap (address: map (port: "${address}:${toString port}")
          [ 53 80 443 445 2049 3773 4455 5000 5432 5900 6379 8080 8086 8099 8443 8787 9443 9444 ]) fleet;
    }
    {
      src = "tag:github-deploy";
      proto = "udp";
      deny = builtins.concatMap (address: map (port: "${address}:${toString port}") [ 22 53 443 ]) fleet;
    }
    {
      src = "tag:gateway";
      accept = [ "${peers.nova}:9443" "${peers.nova}:9444" ];
      deny = [
        "${peers.nova}:22" "${peers.nova}:53" "${peers.nova}:443" "${peers.nova}:8096"
        "${peers.lake}:22" "${peers.lake}:8787" "${peers.lake}:2049" "${peers.lake}:8086"
        "${peers.lake}:445" "${peers.lake}:5000" "${peers.lake}:8443" "${peers.comet}:22"
      ];
    }
    {
      src = peers.nova;
      accept = [ "${peers.lake}:8787" "${peers.lake}:5000" ];
      deny = [ "${peers.lake}:445" "${peers.lake}:8086" "${peers.lake}:22" "${peers.lake}:5432" "${peers.lake}:6379" "${peers.lake}:8443" "${peers.comet}:22" ];
    }
    {
      src = peers.lake;
      deny = [ "${peers.nova}:22" "${peers.nova}:443" "${peers.comet}:22" "${peers.tower}:8080" ];
    }
    {
      src = luna;
      accept = (map (host: "${host}:22") fleet) ++ [
        "${peers.nova}:53" "${peers.nova}:80" "${peers.nova}:443" "${peers.nova}:4455" "${peers.nova}:5900"
        "${peers.tower}:3773" "${peers.tower}:8080" "${peers.tower}:443" "${peers.lake}:3773"
        "${peers.lake}:445" "${peers.lake}:8124"
      ] ++ (map (port: "${peers.lake}:${toString port}") previewPorts);
      deny = [
        "${peers.nova}:8096" "${peers.nova}:3001" "${peers.nova}:9000" "${peers.nova}:8099"
        "${peers.lake}:5432" "${peers.lake}:6379" "${peers.lake}:8086" "${peers.lake}:8787"
        "${peers.lake}:2049" "${peers.lake}:139" "${peers.lake}:8099" "${peers.lake}:12345"
      ];
    }
    {
      src = luna;
      proto = "udp";
      accept = [ "${peers.nova}:53" ];
      deny = [ "${peers.nova}:443" "${peers.lake}:53" "${peers.lake}:8443" ];
    }
    {
      src = rachel;
      accept = [ "${peers.nova}:53" "${peers.nova}:9443" ];
      deny = [
        "${peers.nova}:22" "${peers.nova}:80" "${peers.nova}:443" "${peers.nova}:8096"
        "${peers.nova}:4455" "${peers.nova}:5900" "${peers.nova}:9444" "${peers.nova}:8099"
        "${peers.lake}:22" "${peers.lake}:443" "${peers.lake}:445" "${peers.lake}:3773" "${peers.lake}:5000"
        "${peers.lake}:8124" "${peers.lake}:8086" "${peers.lake}:8443" "${peers.tower}:8080" "${peers.comet}:22"
      ] ++ (map (port: "${peers.lake}:${toString port}") previewPorts);
    }
    {
      src = rachel;
      proto = "udp";
      accept = [ "${peers.nova}:53" ];
      deny = [ "${peers.nova}:9443" "${peers.lake}:53" ];
    }
  ] ++ map (host: {
    src = host;
    accept = [ "${peers.lake}:445" "${peers.lake}:5000" "${peers.nova}:53" "${peers.nova}:443" ];
    deny = [ "${peers.nova}:8099" "${peers.lake}:8086" "${peers.lake}:5432" ];
  }) [ peers.comet peers.pulsar ];
}
