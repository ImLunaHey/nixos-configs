{ pkgs, ... }:
let
  errors = import ./error-pages.nix;
in {
  # Refuse public onboarding until the operator allows their IP at runtime.
  # Empty this file and reload Caddy once the Pocket ID administrator is registered.
  systemd.services.gateway-bootstrap = {
    before = [ "caddy.service" ];
    serviceConfig = { Type = "oneshot"; RemainAfterExit = true; };
    script = ''
      install -d -m 0755 /var/lib/gateway-bootstrap
      if [ ! -e /var/lib/gateway-bootstrap/access.caddy ]; then
        printf '%s\n' '@bootstrapDenied not remote_ip 127.0.0.1 ::1' \
          'respond @bootstrapDenied "Initial setup is restricted" 403' \
          > /var/lib/gateway-bootstrap/access.caddy
        chmod 0644 /var/lib/gateway-bootstrap/access.caddy
      fi
    '';
    path = [ pkgs.coreutils ];
  };
  systemd.services.caddy = {
    requires = [ "gateway-bootstrap.service" ];
    after = [ "gateway-bootstrap.service" ];
  };
  services.caddy = {
    enable = true;
    email = "xo@wvvw.me";
    virtualHosts."flaked.org".extraConfig = ''
      ${errors.handlers}
      timeouts {
        read_timeout 1m
      }
      root * ${./site}
      encode zstd gzip
      header {
        Alt-Svc "clear"
        Strict-Transport-Security "max-age=31536000"
        X-Content-Type-Options "nosniff"
        Referrer-Policy "no-referrer"
        Content-Security-Policy "default-src 'none'; style-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
        Permissions-Policy "camera=(), microphone=(), geolocation=()"
      }
      # Keep the service document outside the public site's filesystem root.
      handle /oauth2/* {
        header Content-Security-Policy "default-src 'none'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; form-action 'self'; base-uri 'none'; frame-ancestors 'none'"
        header Cache-Control "no-store"
        reverse_proxy 127.0.0.1:4180 {
          ${errors.proxy}
        }
      }
      @services path /services /services/
      handle @services {
        route {
          forward_auth 127.0.0.1:4180 {
            uri /oauth2/auth
          }
          root * ${./portal}
          rewrite * /services.html
          header Cache-Control "no-store"
          file_server
        }
      }
      handle {
        file_server
      }
    '';
    virtualHosts."id.flaked.org".extraConfig = ''
      ${errors.handlers}
      timeouts {
        read_timeout 1m
      }
      import /var/lib/gateway-bootstrap/access.caddy
      reverse_proxy 127.0.0.1:1411 {
          ${errors.proxy}
        }
    '';
    virtualHosts."romm.flaked.org".extraConfig = ''
      ${errors.handlers}
      timeouts {
        read_timeout 1m
      }
      header Alt-Svc "clear"
      header Strict-Transport-Security "max-age=31536000"
      header X-Content-Type-Options "nosniff"
      header Referrer-Policy "same-origin"
      reverse_proxy https://100.106.184.73:9444 {
        ${errors.proxy}
        header_up Host romm.flaked.org
        transport http {
          tls_server_name romm.flaked.org
        }
      }
    '';
    virtualHosts."jellyfin.flaked.org".extraConfig = ''
      ${errors.handlers}
      timeouts {
        read_timeout 1m
      }
      # Public ingress exposes TCP/443, so do not advertise unavailable QUIC.
      header Alt-Svc "clear"
      header Strict-Transport-Security "max-age=31536000"
      header X-Content-Type-Options "nosniff"
      header Referrer-Policy "same-origin"
      reverse_proxy https://100.106.184.73:9443 {
        ${errors.proxy}
        header_up Host jellyfin.flaked.org
        transport http {
          tls_server_name jellyfin.flaked.org
        }
      }
    '';
  };
  networking.firewall.allowedTCPPorts = [ 80 443 ];
}
