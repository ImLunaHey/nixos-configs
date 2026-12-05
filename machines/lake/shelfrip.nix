{ config, lib, pkgs, thediscdbScan, ... }:
let
  package = pkgs.callPackage ../../packages/shelfrip { };
  address = "100.94.132.48";
  hostname = "selfrip.flaked.org";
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
in
{
  imports = [ ../../modules/cloudflare-dns.nix ];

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

  boot.kernelModules = [ "sg" ];
  services.udev.extraRules = ''
    SUBSYSTEM=="block", KERNEL=="sr[0-9]*", GROUP="shelfrip", MODE="0660"
    SUBSYSTEM=="scsi_generic", ATTRS{type}=="5", GROUP="shelfrip", MODE="0660"
  '';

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
      ReadWritePaths = [ ripDirectory ] ++ libraryDirectories;
      PrivateTmp = true;
      # Keep optical devices and host disc mounts visible.
      PrivateDevices = false;
    };
  };

  services.caddy = {
    enable = true;
    openFirewall = false;
    package = pkgs.caddy.withPlugins {
      plugins = [ "github.com/caddy-dns/cloudflare@v0.2.4" ];
      hash = "sha256-QSiwKqKvSxhksWBF4/MlBOpyXba5xOQ2sRwA0R7399E=";
    };
    virtualHosts.${hostname}.extraConfig = ''
      bind ${address}
      tls {
        dns cloudflare {env.CLOUDFLARE_API_TOKEN}
        resolvers 1.1.1.1
      }
      reverse_proxy 127.0.0.1:8765
    '';
  };
  services.cloudflare-dns = {
    enable = true;
    zone = "flaked.org";
    ip = address;
  };
  sops.secrets.cloudflare_api_token = {
    restartUnits = [ "caddy.service" "cloudflare-dns-sync.service" ];
  };
  systemd.services.caddy = {
    after = [ "tailscale-autoauth.service" "shelfrip.service" ];
    wants = [ "tailscale-autoauth.service" "shelfrip.service" ];
    startLimitIntervalSec = lib.mkForce 0;
    serviceConfig = {
      EnvironmentFile = config.sops.secrets.cloudflare_api_token.path;
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 80 443 ];
}
