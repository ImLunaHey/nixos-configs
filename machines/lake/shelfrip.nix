{ lib, pkgs, ... }:
let
  package = pkgs.callPackage ../../packages/shelfrip { };
  address = "100.94.132.48";
  port = 8787;
  origin = "http://${address}:${toString port}";
  ripDirectory = "/mnt/storage/rips/shelfrip";
  libraryDirectory = "/mnt/storage/media/shelfrip";
  initialSettings = pkgs.writeText "shelfrip-initial-settings.json" (builtins.toJSON {
    output_root = ripDirectory;
    plex_library_root = libraryDirectory;
    auto_rip = false;
    auto_file = false;
    app_window = false;
    tray_icon = false;
    sounds = false;
  });
  proxyConfig = pkgs.writeText "shelfrip-Caddyfile" ''
    {
      admin off
      auto_https off
    }
    ${origin} {
      bind ${address}
      reverse_proxy 127.0.0.1:8765
    }
  '';
in
{
  nixpkgs.config.allowUnfreePredicate = pkg: lib.getName pkg == "makemkv";

  users.groups.shelfrip = { };
  users.users.shelfrip = {
    isSystemUser = true;
    group = "shelfrip";
    home = "/var/lib/shelfrip";
  };

  boot.kernelModules = [ "sg" ];
  services.udev.extraRules = ''
    SUBSYSTEM=="block", KERNEL=="sr[0-9]*", GROUP="shelfrip", MODE="0660"
    SUBSYSTEM=="scsi_generic", ATTRS{type}=="5", GROUP="shelfrip", MODE="0660"
  '';

  # Own only dedicated subdirectories, leaving the existing library untouched.
  systemd.services.shelfrip-storage = {
    description = "Create ShelfRip's media directories";
    requires = [ "zfs-mount.service" ];
    after = [ "zfs-mount.service" "systemd-tmpfiles-setup.service" ];
    before = [ "shelfrip.service" ];
    unitConfig.RequiresMountsFor = [ "/mnt/storage" ];
    serviceConfig.Type = "oneshot";
    serviceConfig.RemainAfterExit = true;
    script = ''
      test "$(${pkgs.util-linux}/bin/findmnt -n -o FSTYPE -T /mnt/storage)" = zfs
      ${pkgs.coreutils}/bin/install -d -m 0755 -o shelfrip -g shelfrip \
        ${ripDirectory} ${libraryDirectory}
    '';
  };

  systemd.services.shelfrip = {
    description = "ShelfRip disc ripping service";
    wantedBy = [ "multi-user.target" ];
    requires = [ "shelfrip-storage.service" ];
    after = [ "network-online.target" "shelfrip-storage.service" ];
    wants = [ "network-online.target" ];
    unitConfig.RequiresMountsFor = [ ripDirectory libraryDirectory ];
    path = with pkgs; [ makemkv cyanrip mkvtoolnix ffmpeg tesseract handbrake systemd util-linux ];
    environment = {
      HOME = "/var/lib/shelfrip";
      SHELFRIP_DATA = "/var/lib/shelfrip";
      SHELFRIP_EXTERNAL_ORIGIN = origin;
    };
    preStart = ''
      if [ ! -e /var/lib/shelfrip/config.json ]; then
        install -m 0600 ${initialSettings} /var/lib/shelfrip/config.json
      fi
    '';
    serviceConfig = {
      User = "shelfrip";
      Group = "shelfrip";
      StateDirectory = "shelfrip";
      StateDirectoryMode = "0700";
      WorkingDirectory = "/var/lib/shelfrip";
      ExecStart = "${package}/bin/shelfrip --background --port=8765";
      Restart = "always";
      RestartSec = "5s";
      TimeoutStopSec = "45s";
      KillMode = "control-group";
      UMask = "0022";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      ReadWritePaths = [ ripDirectory libraryDirectory ];
      PrivateTmp = true;
      # Keep optical devices and host disc mounts visible.
      PrivateDevices = false;
    };
  };

  systemd.services.shelfrip-proxy = {
    description = "ShelfRip Tailscale reverse proxy";
    wantedBy = [ "multi-user.target" ];
    after = [ "tailscale-autoauth.service" "shelfrip.service" ];
    wants = [ "tailscale-autoauth.service" "shelfrip.service" ];
    unitConfig.StartLimitIntervalSec = 0;
    serviceConfig = {
      DynamicUser = true;
      ExecStart = "${pkgs.caddy}/bin/caddy run --config ${proxyConfig} --adapter caddyfile";
      Restart = "always";
      RestartSec = "5s";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
    };
  };

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ port ];
}
