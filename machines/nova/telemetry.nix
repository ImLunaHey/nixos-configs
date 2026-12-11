{ ... }:
let peers = import ../../infrastructure/tailscale.nix; in {
  imports = [ ../gateway/telemetry-module.nix ];
  services.fleetTelemetry = {
    enable = true;
    bind = "0.0.0.0";
    interface = "enp1s0";
    firewallInterface = "tailscale0";
    client = peers.tower;
    intelGPU = true;
    extraEnvironment.INTEL_GPU_NAME = "Intel UHD · N100";
  };
}
