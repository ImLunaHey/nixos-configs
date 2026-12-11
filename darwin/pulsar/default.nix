{ ... }:

# pulsar — Mac mini (Apple Silicon). macOS account: xo.
{
  imports = [
    ./networking.nix
  ];

  networking.hostName = "pulsar";
  networking.computerName = "pulsar";
  networking.localHostName = "pulsar";

  # The macOS account nix-darwin applies user-scoped settings (defaults,
  # homebrew) for. Must be an account that already exists on the machine.
  system.primaryUser = "xo";
  users.users.xo = {
    name = "xo";
    home = "/Users/xo";
  };

  # Keep Lake's media share mounted for Finder and local media tools. The SMB
  # password stays in the login keychain rather than entering the Nix store.
  launchd.user.agents.mount-lake-media = {
    script = ''
      if ! /sbin/mount | /usr/bin/grep -Fq '//luna@lake/media on '; then
        /usr/bin/osascript -e 'mount volume "smb://luna@lake/media"'
      fi
    '';
    serviceConfig = {
      RunAtLoad = true;
      StartInterval = 300;
      LimitLoadToSessionType = "Aqua";
    };
  };

  # Attach the shared user environment to this machine's account.
  home-manager.users.xo = {
    imports = [ ../../home/common.nix ];
    home.username = "xo";
    home.homeDirectory = "/Users/xo";
  };
}
