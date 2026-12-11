{ pkgs, self }:
let
  lake = self.nixosConfigurations.lake.config;
  containers = lake.virtualisation.oci-containers.containers;
  infisical = containers.infisical;
  pg = containers.infisical-postgres;
  proxy = self.nixosConfigurations.nova.config.services.caddy.virtualHosts."infisical.flaked.org".extraConfig;
  policy = import ../infrastructure/tailnet-policy.nix;
  config = builtins.fromJSON (builtins.readFile self.packages.x86_64-linux.infisical-config);
in
assert !lake.services.postgresql.enable;
assert pg.ports == [];
assert pg.volumes == [ "/var/lib/infisical/postgres:/var/lib/postgresql/data" ];
assert containers.infisical-redis.ports == [];
assert infisical.ports == [ "100.94.132.48:8086:8080" ];
assert builtins.all (name: !(builtins.hasAttr name infisical.environment))
  [ "ENCRYPTION_KEY" "AUTH_SECRET" "DB_CONNECTION_URI" "INSTANCE_SETUP_TOKEN" ];
assert infisical.environmentFiles == [ "/run/secrets/infisical-backend" ];
assert pkgs.lib.hasInfix "bind 100.106.184.73" proxy;
assert pkgs.lib.hasInfix "reverse_proxy 100.94.132.48:8086" proxy;
assert lake.systemd.timers.infisical-backup.timerConfig.Persistent;
assert builtins.any (test: test.src == "tag:gateway" && builtins.elem "100.94.132.48:8086" test.deny) policy.tests;
assert builtins.length (builtins.attrNames config.resource.infisical_project) == 6;
assert builtins.all (identity: identity.role == "no-access") (builtins.attrValues config.resource.infisical_identity);
assert builtins.all (membership: membership.roles == [{ role_slug = "viewer"; }])
  (builtins.attrValues config.resource.infisical_project_identity);
assert !(builtins.hasAttr "infisical_secret" config.resource);
assert !(builtins.hasAttr "infisical_identity_universal_auth_client_secret" config.resource);
pkgs.runCommand "infrastructure-invariants" { } ''
  ${pkgs.python3}/bin/python3 ${./tailnet-policy.py} ${self.packages.x86_64-linux.tailscale-policy}
  touch "$out"
''
