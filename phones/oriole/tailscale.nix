{ config, pkgs, ... }:
let
  state = "/nix/var/oriole-tailscale";
  ts = config.services.tailscale.package;
  loginSocket = "/run/oriole-tailscale-login.sock";
  login = pkgs.writeShellScriptBin "oriole-tailscale-login" ''
    exec ${pkgs.netcat-openbsd}/bin/nc -d -U ${loginSocket}
  '';
in
{
  services.tailscale = {
    enable = true;
    # Google's GS101 kernel provides ip_tables and ip6_tables without nftables.
    package = pkgs.tailscale.override {
      iptables = pkgs.iptables.override { nftablesCompat = false; };
    };
    disableTaildrop = true;
    disableUpstreamLogging = true;
    openFirewall = false;
  };
  environment.systemPackages = [ login ];
  systemd.services.tailscaled = {
    # The UI stops the Nix daemon socket before syncing the shared ext4 volume.
    requires = [ "oriole-check.service" ];
    after = [ "oriole-check.service" ];
    environment.TS_DEBUG_FIREWALL_MODE = "iptables";
    preStart = ''
      set -eu
      test "$(cat /sys/class/misc/tun/dev)" = 10:200
      test ! -L /dev/net
      mkdir -p /dev/net
      test ! -L /dev/net/tun
      if ! test -e /dev/net/tun; then
        mknod -m 0600 /dev/net/tun c 10 200
      fi
      test -c /dev/net/tun
      test "$(stat -c '%t:%T:%u:%a' /dev/net/tun)" = a:c8:0:600

      test -f /nix/var/nix/.oriole-registered
      test "$(stat -c %d /nix/var)" != "$(stat -c %d /)"
      test ! -L ${state}
      install -d -m 0700 -o root -g root ${state}
    '';
    serviceConfig = {
      # /var lives in RAM. Keep the node identity under root-owned /nix/var.
      ExecStart = [
        ""
        "${ts}/bin/tailscaled --state=${state}/tailscaled.state --statedir=${state} --socket=/run/tailscale/tailscaled.sock --port=\${PORT} $FLAGS"
      ];
      UMask = "0077";
      TimeoutStopSec = "6s";
    };
  };

  # The paired non-root account can request this fixed login operation
  # without sudo, a reusable auth key, or general tailscaled operator rights.
  systemd.sockets.oriole-tailscale-login = {
    wantedBy = [ "sockets.target" ];
    socketConfig = {
      ListenStream = loginSocket;
      SocketGroup = "luna";
      SocketMode = "0660";
      Accept = true;
      MaxConnections = 1;
    };
  };
  systemd.services."oriole-tailscale-login@" = {
    after = [ "tailscaled.service" ];
    requires = [ "tailscaled.service" ];
    serviceConfig = {
      StandardInput = "socket";
      StandardOutput = "socket";
      StandardError = "socket";
      ExecStart = "${ts}/bin/tailscale up --hostname=oriole --shields-up --accept-dns=false --accept-routes=false --ssh=false --timeout=5m";
    };
  };
}
