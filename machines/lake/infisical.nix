{ config, lib, pkgs, ... }:
let
  peers = import ../../infrastructure/tailscale.nix;
  images = builtins.fromJSON (builtins.readFile ../../infrastructure/infisical-images.json);
  recipients = [
    "age1amshxsjls4ma6u76mhd632228r4kz7kykmh72nvv4m590u8h8sdswe42l6"
    "age1jjwjcvzuk5dy25esxk4vcxmyqm3watmze7cndkpdvag28lydzd7s2kwjgx"
  ];
  backup = pkgs.writeShellApplication {
    name = "infisical-backup";
    runtimeInputs = with pkgs; [ docker age coreutils findutils util-linux ];
    text = ''
      umask 077
      dir="''${INFISICAL_BACKUP_DIR:-/var/backups/infisical}"
      database_container="''${INFISICAL_POSTGRES_CONTAINER:-infisical-postgres}"
      mkdir -p "$dir"
      chmod 700 "$dir"
      exec 9>"$dir/.lock"
      flock 9
      temporary="$(mktemp "$dir/.dump.XXXXXX")"
      trap 'rm -f "$temporary"' EXIT
      docker exec "$database_container" pg_dump -U infisical -Fc infisical \
        | age ${pkgs.lib.concatMapStringsSep " " (r: "-r ${r}") recipients} > "$temporary"
      test -s "$temporary"
      mv "$temporary" "$dir/$(date -u +%Y%m%dT%H%M%S)-$(cat /proc/sys/kernel/random/uuid).dump.age"
      find "$dir" -maxdepth 1 -type f -name '*.dump.age' -mtime +14 -delete
    '';
  };
in {
  # A separate container cluster: never reopen /var/lib/postgresql or the
  # preserved Anvil/the_catalogue database backups.
  sops.secrets = {
    infisical-backend = {
      sopsFile = ../../secrets/infisical.json;
      format = "json";
      key = "backend_env";
      restartUnits = [ "docker-infisical.service" ];
    };
    infisical-postgres = {
      sopsFile = ../../secrets/infisical.json;
      format = "json";
      key = "postgres_env";
      restartUnits = [ "docker-infisical-postgres.service" ];
    };
  };
  systemd.tmpfiles.rules = [
    "d /var/lib/infisical 0700 root root -"
    "d /var/lib/infisical/postgres 0700 root root -"
    "d /var/lib/infisical/redis 0700 root root -"
    "d /var/backups/infisical 0700 root root -"
  ];
  systemd.services.infisical-network = {
    description = "Private container network for Infisical";
    after = [ "docker.service" ];
    requires = [ "docker.service" ];
    serviceConfig = { Type = "oneshot"; RemainAfterExit = true; };
    path = [ pkgs.docker ];
    script = ''
      docker network inspect infisical >/dev/null 2>&1 || docker network create infisical
    '';
  };
  virtualisation.oci-containers = {
    backend = "docker";
    containers = {
      infisical-postgres = {
        image = images.postgres.image;
        environment = { POSTGRES_USER = "infisical"; POSTGRES_DB = "infisical"; };
        environmentFiles = [ config.sops.secrets.infisical-postgres.path ];
        volumes = [ "/var/lib/infisical/postgres:/var/lib/postgresql/data" ];
        extraOptions = [ "--network=infisical" ];
      };
      infisical-redis = {
        image = images.redis.image;
        cmd = [ "redis-server" "--appendonly" "yes" ];
        volumes = [ "/var/lib/infisical/redis:/data" ];
        extraOptions = [ "--network=infisical" ];
      };
      infisical = {
        image = images.infisical.image;
        dependsOn = [ "infisical-postgres" "infisical-redis" ];
        environmentFiles = [ config.sops.secrets.infisical-backend.path ];
        environment = {
          NODE_ENV = "production";
          HOST = "0.0.0.0";
          PORT = "8080";
          SITE_URL = "https://infisical.flaked.org";
          HTTPS_ENABLED = "true";
          REDIS_URL = "redis://infisical-redis:6379";
        };
        ports = [ "${peers.lake}:8086:8080" ];
        extraOptions = [ "--network=infisical" ];
      };
    };
  };
  systemd.services.docker-infisical-postgres = {
    after = [ "infisical-network.service" "sops-install-secrets.service" ];
    requires = [ "infisical-network.service" "sops-install-secrets.service" ];
  };
  systemd.services.docker-infisical-redis = {
    after = [ "infisical-network.service" ];
    requires = [ "infisical-network.service" ];
  };
  systemd.services.docker-infisical = {
    after = [ "tailscaled.service" "sops-install-secrets.service" ];
    wants = [ "tailscaled.service" ];
    requires = [ "sops-install-secrets.service" ];
    path = [ pkgs.docker pkgs.coreutils ];
    # Upstream runs migrations at startup. Back up the existing schema first,
    # and refuse startup if either dependency or the backup fails.
    preStart = ''
      ready=0
      for attempt in $(seq 1 60); do
        if docker exec infisical-postgres pg_isready -h 127.0.0.1 -U infisical -d infisical >/dev/null 2>&1 \
          && docker exec infisical-redis redis-cli ping | grep -qx PONG; then
          ready=1
          break
        fi
        sleep 2
      done
      test "$ready" = 1
      ${backup}/bin/infisical-backup
    '';
    serviceConfig.TimeoutStartSec = lib.mkForce "10min";
  };
  systemd.services.infisical-backup = {
    description = "Encrypted Infisical PostgreSQL backup";
    after = [ "docker-infisical-postgres.service" ];
    requires = [ "docker-infisical-postgres.service" ];
    serviceConfig = {
      Type = "oneshot";
      UMask = "0077";
      ExecStart = "${backup}/bin/infisical-backup";
    };
  };
  systemd.timers.infisical-backup = {
    wantedBy = [ "timers.target" ];
    timerConfig = { OnCalendar = "daily"; Persistent = true; RandomizedDelaySec = "15min"; };
  };
}
