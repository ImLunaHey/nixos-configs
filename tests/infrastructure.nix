{ pkgs, self }:
pkgs.runCommand "tailnet-policy-invariants" { } ''
  ${pkgs.python3}/bin/python3 ${./tailnet-policy.py} ${self.packages.x86_64-linux.tailscale-policy}
  touch "$out"
''
