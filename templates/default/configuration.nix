{ ... }:
{
  networking.hostName = "example";
  homelabBase = {
    user = {
      name = "admin";
      authorizedKeys = [ "ssh-ed25519 REPLACE_WITH_YOUR_PUBLIC_KEY" ];
      passwordlessSudo = true;
    };
    ssh.enable = true;
    vpn.provider = "none"; # "tailscale" is also supported.
  };
  system.stateVersion = "26.05";
}
