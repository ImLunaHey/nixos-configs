{ pkgs, terranix }:
let
  inherit (pkgs) lib;
  stacks = [ "tailscale" ];
  configs = lib.genAttrs stacks (name: terranix.lib.terranixConfiguration {
    inherit pkgs;
    modules = [ (./. + "/${name}.nix") ];
  });
  commands = lib.genAttrs stacks (name: pkgs.writeShellApplication {
    name = "infra-${name}";
    runtimeInputs = [ pkgs.opentofu pkgs.coreutils ]
      ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.util-linux pkgs.age pkgs.gnutar ];
    text = ''
      umask 077
      state_root="''${XDG_STATE_HOME:-$HOME/.local/state}/nixos-configs/provisioning"
      workdir="$state_root/${name}"
      mkdir -p "$workdir"
      chmod 700 "$workdir"
      cd "$workdir"
      ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        # Serialize init/import/manual operations and the entire plan/apply pair.
        exec 9> .operator.lock
        flock -w 600 9
      ''}
      ln -sfn ${configs.${name}} config.tf.json
      cp ${./. + "/locks/${name}.hcl"} .terraform.lock.hcl
      chmod 600 .terraform.lock.hcl
      command="''${1:-plan}"
      if [[ $# -gt 0 ]]; then shift; fi
      case "$command" in
        init) exec tofu init -input=false -lockfile=readonly "$@" ;;
        validate|plan|apply|import|show|output|state|deploy) ;;
        *) echo "Usage: infra-${name} [init|validate|plan|apply|import|show|output|state|deploy] [arguments...]" >&2; exit 2 ;;
      esac
      tofu init -input=false -lockfile=readonly >&2
      if [[ "$command" == deploy ]]; then
        ${if pkgs.stdenv.hostPlatform.isLinux then ''
          if [[ $# -ne 0 || ! -s terraform.tfstate ]]; then
            echo "deploy requires an imported state and accepts no arguments" >&2
            exit 1
          fi
          if ! tofu state list | ${pkgs.gnugrep}/bin/grep -qx tailscale_acl.fleet; then
            echo "Import tailscale_acl.fleet before enabling automated apply" >&2
            exit 1
          fi
          mkdir -p backups
          chmod 700 backups
          backup_state() {
            local snapshot temporary
            snapshot="$(date -u +%Y%m%dT%H%M%SZ)-$(cat /proc/sys/kernel/random/uuid).tar.age"
            temporary=$(mktemp backups/.snapshot.XXXXXX)
            if ! tar -cf - terraform.tfstate | age -R ${../state-backup-recipients.txt} -o "$temporary"; then
              rm -f "$temporary"
              return 1
            fi
            mv "$temporary" "backups/$snapshot"
            ln -sfn "$snapshot" backups/latest.tar.age
          }
          plan=$(mktemp reviewed.XXXXXX.tfplan)
          # Invoked indirectly by the EXIT trap.
          # shellcheck disable=SC2329
          finish() {
            local status=$?
            rm -f "$plan"
            if ! backup_state; then
              echo "Failed to back up policy state" >&2
              exit 1
            fi
            exit "$status"
          }
          trap 'finish' EXIT
          backup_state
          tofu plan -input=false -out="$plan"
          tofu apply -input=false "$plan"
          exit 0
        '' else ''
          echo "Run deploy on Lake; macOS commands are for local validation only" >&2
          exit 1
        ''}
      fi
      exec tofu "$command" "$@"
    '';
  });
in {
  packages = {
    tailscale-policy = (pkgs.formats.json { }).generate "tailnet-policy.json" (import ../tailnet-policy.nix);
    tailscale-config = configs.tailscale;
  } // lib.mapAttrs' (name: value: lib.nameValuePair "infra-${name}" value) commands;
  apps = lib.mapAttrs' (name: value: lib.nameValuePair "infra-${name}" {
    type = "app";
    program = "${value}/bin/infra-${name}";
  }) commands;
}
