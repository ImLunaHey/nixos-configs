{ config, lib, pkgs, ... }:
let
  # A headless Wayland output keeps OBS alive when no remote viewer is connected.
  # Use the Intel render node directly; no physical display or seat is needed.
  sessionReady = pkgs.writeShellScript "obs-session-ready" ''
    ${pkgs.systemd}/bin/systemctl --user import-environment WAYLAND_DISPLAY SWAYSOCK
    ${pkgs.systemd}/bin/systemd-notify --ready
    ${pkgs.systemd}/bin/systemctl --user --no-block start obs-session.target
  '';
  swayConfig = pkgs.writeText "obs-sway.conf" ''
    xwayland disable
    output HEADLESS-1 mode 1920x1080@60Hz
    seat seat0 fallback true
    default_border none
    for_window [app_id="com.obsproject.Studio"] inhibit_idle fullscreen
    exec ${sessionReady}
  '';
  sessionService = {
    wantedBy = [ "obs-session.target" ];
    partOf = [ "obs-session.target" ];
    after = [ "obs-desktop.service" ];
    requisite = [ "obs-desktop.service" ];
    unitConfig.ConditionUser = "obs";
    serviceConfig = {
      Restart = "always";
      RestartSec = 3;
      UMask = "0077";
    };
  };
in
{
  programs.obs-studio = {
    enable = true;
    # The pinned OBS package includes browser sources and WebSocket support.
  };

  users.users.obs = {
    isNormalUser = true;
    home = "/var/lib/obs";
    createHome = true;
    homeMode = "0700";
    group = "obs";
    extraGroups = [ "video" "render" "audio" ];
    # Start the user manager at boot without an interactive login.
    linger = true;
  };
  users.groups.obs = { };

  services.dbus.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
    wireplumber.enable = true;
  };
  fonts.enableDefaultPackages = true;
  environment.systemPackages = with pkgs; [ libva-utils v4l-utils ];

  # These listeners are reachable only through the existing Tailscale interface.
  # Do not add them to the global/LAN allowedTCPPorts or the public reverse proxy.
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 4455 5900 ];

  systemd.user.targets.obs-session = {
    description = "Nova OBS streaming session";
    bindsTo = [ "obs-desktop.service" ];
    after = [ "obs-desktop.service" ];
    unitConfig.ConditionUser = "obs";
  };

  systemd.user.services.obs-desktop = {
    description = "Headless Wayland desktop for OBS";
    wantedBy = [ "default.target" ];
    unitConfig.ConditionUser = "obs";
    # Sway runs config `exec` commands through `sh` found on PATH. The bare
    # systemd service PATH has no shell, so the readiness hook otherwise fails.
    path = [ pkgs.bash ];
    environment = {
      WLR_BACKENDS = "headless";
      WLR_RENDERER = "gles2";
      WLR_RENDER_DRM_DEVICE = "/dev/dri/renderD128";
      WLR_LIBINPUT_NO_DEVICES = "1";
      XDG_SESSION_TYPE = "wayland";
      XDG_CURRENT_DESKTOP = "sway";
    };
    serviceConfig = {
      Type = "notify";
      NotifyAccess = "all";
      ExecStart = "${pkgs.sway-unwrapped}/bin/sway --config ${swayConfig}";
      Restart = "always";
      RestartSec = 3;
      TimeoutStartSec = 30;
      UMask = "0077";
    };
  };

  systemd.user.services.obs-studio = lib.recursiveUpdate sessionService {
    description = "OBS Studio (controlled by OBS Blade)";
    wants = [ "pipewire.service" "pipewire-pulse.service" "wireplumber.service" ];
    environment.QT_QPA_PLATFORM = "wayland";
    preStart = ''
      ${pkgs.python3}/bin/python3 ${./obs-init.py}
    '';
    serviceConfig = {
      ExecStart = "${config.programs.obs-studio.finalPackage}/bin/obs --disable-shutdown-check";
      # Give OBS time to save scenes/profiles and finish an active recording.
      KillSignal = "SIGINT";
      TimeoutStopSec = 30;
    };
  };

  systemd.user.services.obs-vnc = lib.recursiveUpdate sessionService {
    description = "Remote access to the OBS desktop over Tailscale";
    # obs-init.py creates the private VNC configuration before OBS starts.
    after = [ "obs-desktop.service" "obs-studio.service" ];
    preStart = ''
      ${pkgs.python3}/bin/python3 ${./obs-init.py}
      if [ ! -s "$HOME/.config/wayvnc/rsa.pem" ]; then
        # neatvnc expects a PKCS#1 key, not OpenSSL 3's default PKCS#8 format.
        ${pkgs.openssl}/bin/openssl genrsa -traditional -out "$HOME/.config/wayvnc/rsa.pem" 2048
      fi
    '';
    serviceConfig.ExecStart = "${pkgs.wayvnc}/bin/wayvnc --config %h/.config/wayvnc/config";
  };
}
