# Personal settings for the Pixel 6. Keep the server and disk provisioning
# profiles out of this host. The port supplies hardware and recovery policy.
{ ... }:
{
  imports = [ ./switch.nix ];
  networking.hostName = "oriole";
  system.stateVersion = "26.05";
  users.users.luna.isNormalUser = true;
  # Add aarch64-linux packages here, or use a persistent user profile.
  environment.systemPackages = [ ];
}
