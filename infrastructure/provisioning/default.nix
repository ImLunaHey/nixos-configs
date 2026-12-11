{ pkgs, terranix }:
let
  inherit (pkgs) lib;
  stacks = [ "tailscale" "infisical" ];
  configs = lib.genAttrs stacks (name: terranix.lib.terranixConfiguration {
    inherit pkgs;
    modules = [ (./. + "/${name}.nix") ];
  });
  commands = lib.genAttrs stacks (name: pkgs.writeShellApplication {
    name = "infra-${name}";
    runtimeInputs = [ pkgs.opentofu pkgs.coreutils ];
    text = ''
      umask 077
      state_root="''${XDG_STATE_HOME:-$HOME/.local/state}/nixos-configs/provisioning"
      workdir="$state_root/${name}"
      mkdir -p "$workdir"
      chmod 700 "$workdir"
      cd "$workdir"
      ln -sfn ${configs.${name}} config.tf.json
      cp ${./. + "/locks/${name}.hcl"} .terraform.lock.hcl
      chmod 600 .terraform.lock.hcl
      command="''${1:-plan}"
      if [[ $# -gt 0 ]]; then shift; fi
      case "$command" in
        init) exec tofu init -input=false -lockfile=readonly "$@" ;;
        validate|plan|apply|import|show|output|state) ;;
        *) echo "Usage: infra-${name} [init|validate|plan|apply|import|show|output|state] [arguments...]" >&2; exit 2 ;;
      esac
      tofu init -input=false -lockfile=readonly >&2
      exec tofu "$command" "$@"
    '';
  });
in {
  packages = {
    tailscale-policy = (pkgs.formats.json { }).generate "tailnet-policy.json" (import ../tailnet-policy.nix);
    tailscale-config = configs.tailscale;
    infisical-config = configs.infisical;
  } // lib.mapAttrs' (name: value: lib.nameValuePair "infra-${name}" value) commands;
  apps = lib.mapAttrs' (name: value: lib.nameValuePair "infra-${name}" {
    type = "app";
    program = "${value}/bin/infra-${name}";
  }) commands;
}
