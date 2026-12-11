{ ... }: {
  terraform.required_version = ">= 1.9.0";
  terraform.required_providers.tailscale = {
    source = "tailscale/tailscale";
    version = "0.30.0";
  };
  # Authentication is read by the provider from TAILSCALE_* environment variables.
  provider.tailscale.tailnet = "imlunahey.github";
  resource.tailscale_acl.fleet = {
    acl = builtins.toJSON (import ../tailnet-policy.nix);
    overwrite_existing_content = false;
    reset_acl_on_destroy = false;
    lifecycle.prevent_destroy = true;
  };
}
