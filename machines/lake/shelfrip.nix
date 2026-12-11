{ config, lib, pkgs, thediscdbScan, ... }:
let
  package = pkgs.callPackage ../../packages/shelfrip { };
  peers = import ../../infrastructure/tailscale.nix;
  hostname = "shelfrip.flaked.org";
  origin = "https://${hostname}";
  ripDirectory = "/mnt/storage/rips/shelfrip";
  libraryDirectory = "/mnt/storage/media";
  libraryDirectories = map (name: "${libraryDirectory}/${name}") [ "movies" "shows" "music" ];
  prepareStorage = pkgs.writeShellApplication {
    name = "prepare-shelfrip-storage";
    runtimeInputs = with pkgs; [ acl coreutils findutils util-linux zfs ];
    text = builtins.readFile ./prepare-shelfrip-storage.sh;
  };
  initialSettings = pkgs.writeText "shelfrip-initial-settings.json" (builtins.toJSON {
    output_root = ripDirectory;
    plex_library_root = libraryDirectory;
    movies_folder = "${libraryDirectory}/movies";
    tv_folder = "${libraryDirectory}/shows";
    music_library_root = "${libraryDirectory}/music";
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
    http://:8787 {
      bind ${peers.lake}
      @denied not remote_ip ${peers.nova}
      respond @denied "Forbidden" 403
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

  sops.secrets.shelfrip-makemkv-license = {
    sopsFile = ../../secrets/makemkv.json;
    format = "json";
    key = "makemkv_license";
    owner = "shelfrip";
    group = "shelfrip";
    mode = "0400";
    restartUnits = [ "shelfrip.service" ];
  };

  sops.secrets.brrr_token.restartUnits = [ "shelfrip.service" ];

  boot.kernelModules = [ "sg" ];

  # Preserve existing library owners; grant access with named and inherited ACLs.
  systemd.services.shelfrip-storage = {
    description = "Create ShelfRip's media directories";
    requires = [ "zfs-mount.service" ];
    after = [ "zfs-mount.service" "systemd-tmpfiles-setup.service" "lake-media-permissions.service" ];
    before = [ "shelfrip.service" ];
    unitConfig.RequiresMountsFor = [ "/mnt/storage" ];
    serviceConfig.Type = "oneshot";
    serviceConfig.RemainAfterExit = true;
    script = ''
      ${prepareStorage}/bin/prepare-shelfrip-storage shelfrip ${ripDirectory} ${lib.escapeShellArgs libraryDirectories}
    '';
  };

  systemd.services.shelfrip = {
    description = "ShelfRip disc ripping service";
    wantedBy = [ "multi-user.target" ];
    requires = [ "shelfrip-storage.service" ];
    after = [ "network-online.target" "shelfrip-storage.service" "sops-install-secrets.service" ];
    wants = [ "network-online.target" ];
    unitConfig.RequiresMountsFor = [ ripDirectory ] ++ libraryDirectories;
    path = (with pkgs; [ makemkv cyanrip mkvtoolnix ffmpeg tesseract handbrake systemd util-linux ]) ++ [ thediscdbScan ];
    environment = {
      HOME = "/var/lib/shelfrip";
      SHELFRIP_DATA = "/var/lib/shelfrip";
      SHELFRIP_EXTERNAL_ORIGIN = origin;
    };
    preStart = ''
      ${pkgs.python3}/bin/python ${./configure-makemkv.py} \
        ${config.sops.secrets.shelfrip-makemkv-license.path} \
        /var/lib/shelfrip/.MakeMKV/settings.conf
      if [ ! -e /var/lib/shelfrip/config.json ]; then
        install -m 0600 ${initialSettings} /var/lib/shelfrip/config.json
      fi
      ${pkgs.python3}/bin/python ${./configure-shelfrip-brrr.py} \
        "$CREDENTIALS_DIRECTORY/brrr_token" /var/lib/shelfrip/config.json
    '';
    serviceConfig = {
      User = "shelfrip";
      Group = "shelfrip";
      LoadCredential = [ "brrr_token:${config.sops.secrets.brrr_token.path}" ];
      # Default udev rules put optical block and SCSI-generic nodes in cdrom.
      # This also covers devices already connected when the service is deployed.
      SupplementaryGroups = [ "cdrom" ];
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
      ReadWritePaths = [ ripDirectory ] ++ libraryDirectories;
      PrivateTmp = true;
      # Keep optical devices and host disc mounts visible.
      PrivateDevices = false;
    };
  };

  # Nova owns the public hostname and TLS. Leave Lake's existing 443 listener alone.
  systemd.services.shelfrip-proxy = {
    description = "ShelfRip backend proxy for Nova";
    wantedBy = [ "multi-user.target" ];
    after = [ "tailscaled.service" "tailscale-autoauth.service" "shelfrip.service" ];
    wants = [ "tailscaled.service" "tailscale-autoauth.service" "shelfrip.service" ];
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

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 8787 ];
}
