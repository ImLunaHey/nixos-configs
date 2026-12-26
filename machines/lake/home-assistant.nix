{ pkgs, homeAssistantPkgs, ... }:
{
  # ClickHouse already publishes 8123 on loopback. Use Lake's trusted
  # Tailscale interface for the UI without opening a LAN firewall port.
  services.home-assistant = {
    package = homeAssistantPkgs.home-assistant;
    enable = true;
    extraComponents = [
      "apple_tv"
      "command_line"
      "cpuspeed"
      "default_config"
      "gdacs"
      "geo_location"
      "github"
      "google_translate"
      "homekit_controller"
      "jellyfin"
      "local_ip"
      "london_underground"
      "matter"
      "met"
      "mqtt"
      "ollama"
      "open_meteo"
      "pi_hole"
      "playstation_network"
      "radio_browser"
      "rest"
      "rest_command"
      "season"
      "shell_command"
      "shopping_list"
      "systemmonitor"
      "template"
      "thread"
      "unifi"
      "unifiprotect"
      "upnp"
      "uptime"
      "usgs_earthquakes_feed"
      "version"
      "worldclock"
      "xiaomi_miio"
      "xbox"
    ];
    config = {
      default_config = { };
      http.server_port = 8124;
      homeassistant.time_zone = "Europe/London";
      homeassistant.packages = "!include_dir_named packages";
      automation = "!include automations.yaml";
      scene = "!include scenes.yaml";
      script = "!include scripts.yaml";
    };
  };

  # Local packages can read credentials outside the world-readable Nix store.
  systemd.services.home-assistant.path = [
    (pkgs.python3.withPackages (ps: [ ps.python-miio ]))
  ];

  systemd.tmpfiles.rules = [
    "d /var/lib/hass/packages 0700 hass hass -"
    "f /var/lib/hass/automations.yaml 0600 hass hass - []"
    "f /var/lib/hass/scenes.yaml 0600 hass hass - []"
    "f /var/lib/hass/scripts.yaml 0600 hass hass - {}"
  ];

  services.mosquitto = {
    enable = true;
    listeners = [
      {
        address = "127.0.0.1";
        omitPasswordAuth = true;
        settings.allow_anonymous = true;
        acl = [ "topic readwrite #" ];
      }
    ];
  };

  services.matterjs-server = {
    enable = true;
    extraArgs = [ "--primary-interface=enp100s0f1np1" ];
  };
}
