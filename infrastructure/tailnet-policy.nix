let
  peers = import ./tailscale.nix;
  telemetry = builtins.fromJSON (builtins.readFile ./telemetry-grants.json);
in {
  # Full policy imported after PR #93, with Nova's Infisical upstream added.
  # Preserve the existing member and shared-media grants during adoption.
  hosts.nova = peers.nova;
  grants = telemetry.grants ++ [
    { src = [ "tag:gateway" ]; dst = [ peers.nova ]; ip = [ "tcp:9443" "tcp:9444" ]; }
    { src = [ peers.nova ]; dst = [ peers.lake ]; ip = [ "tcp:8787" "tcp:8086" ]; }
    { src = [ "autogroup:member" ]; dst = [ "*" ]; ip = [ "*" ]; }
    { src = [ "rachel.burman@gmail.com" ]; dst = [ "host:nova" ]; ip = [ "53" "8096" ]; }
  ];
  ssh = [{
    action = "check";
    src = [ "autogroup:member" ];
    dst = [ "autogroup:self" ];
    users = [ "autogroup:nonroot" "root" ];
  }];
  tagOwners = {
    "tag:gateway" = [ "autogroup:admin" ];
    "tag:server" = [ "autogroup:admin" ];
    "tag:factory-funnel" = [ "autogroup:admin" ];
  };
  nodeAttrs = [
    { target = [ "autogroup:member" ]; attr = [ "funnel" ]; }
    { target = [ "tag:factory-funnel" ]; attr = [ "funnel" ]; }
  ];
  tests = telemetry.tests ++ [
    {
      src = "tag:gateway";
      accept = [ "${peers.nova}:9443" "${peers.nova}:9444" ];
      deny = [
        "${peers.nova}:22" "${peers.nova}:443" "${peers.nova}:8096"
        "${peers.lake}:22" "${peers.lake}:8787" "${peers.lake}:2049" "${peers.lake}:8086"
      ];
    }
    { src = peers.nova; accept = [ "${peers.lake}:8787" "${peers.lake}:8086" ]; }
  ];
}
