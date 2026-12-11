{ pkgs, ... }:
{
  imports = [ ./hardware-configuration.nix ./killdeer.nix ./tailscale.nix ./pocket-id.nix ./ingress.nix ./home.nix ./telemetry-module.nix ];

  services.fleetTelemetry = {
    enable = true;
    bind = "0.0.0.0";
    interface = "enp1s0";
    firewallInterface = "tailscale0";
    client = "100.75.169.97"; # Tower, matching infrastructure/tailscale.nix.
  };

  virtualisation.oci-containers.backend = "docker";
  virtualisation.docker.enable = true;

  networking.hostName = "gateway";
  networking.firewall.enable = true;
  networking.firewall.allowedTCPPorts = [ 22 ];
  # Keep long-distance HTTPS streams usable under packet loss.
  boot.kernelModules = [ "tcp_bbr" ];
  boot.kernel.sysctl."net.ipv4.tcp_congestion_control" = "bbr";
  time.timeZone = "Europe/London";

  # Preserve the provider's cloud-init networking and recovery user.
  users.users.luna = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keyFiles = [ ./admin.pub ./deploy.pub ];
  };
  services.openssh.settings = {
    PasswordAuthentication = false;
    KbdInteractiveAuthentication = false;
    PermitRootLogin = "no";
  };

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    max-jobs = 1;
    cores = 1;
    auto-optimise-store = true;
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  # Leave space for Nix evaluation on the small VPS.
  zramSwap = { enable = true; memoryPercent = 100; };
  swapDevices = [{ device = "/swapfile"; size = 1024; }];
  services.journald.extraConfig = "SystemMaxUse=100M";
  environment.systemPackages = with pkgs; [ git curl vim ];

  # Keep the original install version when upgrading the OS.
  system.stateVersion = "25.11";
}
