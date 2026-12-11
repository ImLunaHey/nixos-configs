{ pkgs, ... }:
let
  peers = import ../../infrastructure/tailscale.nix;
in
{
  imports = [ ../gateway/telemetry-module.nix ];
  services.fleetTelemetry = {
    enable = true;
    bind = "0.0.0.0";
    interface = "enp100s0f1np1";
    firewallInterface = "tailscale0";
    client = peers.tower;
    extraEnvironment = {
      METRICS_SENSOR_FILE = "/run/lake-display/sensors.txt";
      AMD_GPU_NAME = "Radeon 780M · integrated";
      METRICS_ZFS_POOL = "storage";
      ZPOOL = "${pkgs.zfs}/bin/zpool";
      ZFS = "${pkgs.zfs}/bin/zfs";
    };
  };
}
