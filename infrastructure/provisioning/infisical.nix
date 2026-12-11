{ lib, ... }:
let
  hosts = [ "tower" "lake" "nova" "gateway" "pulsar" "comet" ];
  forHosts = f: lib.genAttrs hosts f;
  ref = type: name: "\${${type}.${name}.id}";
in {
  terraform.required_version = ">= 1.9.0";
  terraform.required_providers.infisical = {
    source = "Infisical/infisical";
    version = "0.20.32";
  };
  # No credentials or secret values are evaluated by Nix or written to the store.
  provider.infisical.host = "\${var.infisical_url}";
  variable.infisical_url = { type = "string"; default = "https://infisical.flaked.org"; };
  variable.infisical_org_id = { type = "string"; description = "Organization created during first-time instance setup."; };
  resource = {
    infisical_project = forHosts (host: {
      name = "Homelab ${host}";
      slug = "homelab-${host}";
      description = "Application secrets for ${host}; bootstrap credentials remain in SOPS.";
      type = "secret-manager";
      should_create_default_envs = false;
      has_delete_protection = true;
      lifecycle.prevent_destroy = true;
    });
    infisical_project_environment = forHosts (host: {
      project_id = ref "infisical_project" host;
      name = "Production";
      slug = "prod";
      position = 1;
      lifecycle.prevent_destroy = true;
    });
    infisical_identity = forHosts (host: {
      name = "${host}-applications";
      org_id = "\${var.infisical_org_id}";
      role = "no-access";
      has_delete_protection = true;
      lifecycle.prevent_destroy = true;
    });
    infisical_project_identity = forHosts (host: {
      project_id = ref "infisical_project" host;
      identity_id = ref "infisical_identity" host;
      roles = [{ role_slug = "viewer"; }];
    });
    infisical_identity_universal_auth = forHosts (host: {
      identity_id = ref "infisical_identity" host;
      access_token_ttl = 900;
      access_token_max_ttl = 3600;
    });
  };
  # Client secrets are issued separately and encrypted with SOPS for the target
  # host. Avoid putting long-lived credential values in OpenTofu state.
  output.project_ids.value = forHosts (ref "infisical_project");
  output.identity_ids.value = forHosts (ref "infisical_identity");
}
