{ pkgs, self }:
assert builtins.any
  (path: builtins.readFile path == builtins.readFile ../machines/gateway/deploy.pub)
  self.nixosConfigurations.tower.config.users.users.luna.openssh.authorizedKeys.keyFiles;
pkgs.runCommand "tailnet-policy-invariants" { } ''
  ${pkgs.python3}/bin/python3 ${./tailnet-policy.py} ${self.packages.x86_64-linux.tailscale-policy} ${../infrastructure/deployment-targets.json}
  touch "$out"
''
