# Accept the local port flake without making the other hosts depend on it.
port:
port.nixosConfigurations.oriole-permanent.extendModules {
  modules = [ ./default.nix ];
}
