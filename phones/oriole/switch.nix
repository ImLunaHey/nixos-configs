{ config, pkgs, lib, orioleUi, oriolePermanent, ... }:
let
  python = pkgs.python3;
  endpoint = pkgs.writeShellScriptBin "oriole-switch" ''
    exec ${python}/bin/python3 -I ${./activate.py} client
  '';
in
{
  assertions = [
    {
      assertion = oriolePermanent && !config.boot.kernel.enable
        && !config.boot.loader.grub.enable && !config.boot.loader.systemd-boot.enable
        && config.networking.hostName == "oriole";
      message = "Oriole switching requires the permanent bootstrap with no bootloader installer.";
    }
  ];
  # switch-to-configuration asks login1 to enumerate user managers.
  # Leave the power button and sleep policy with the phone UI.
  services.logind.enable = lib.mkForce true;
  services.logind.settings.Login = {
    NAutoVTs = 0;
    ReserveVT = 0;
    HandlePowerKey = "ignore";
    HandlePowerKeyLongPress = "ignore";
    HandleSuspendKey = "ignore";
    HandleHibernateKey = "ignore";
    IdleAction = "ignore";
  };
  system.switch.enable = true;
  system.tools.nixos-rebuild.enable = lib.mkForce true;
  environment.systemPackages = [ endpoint ];
  # Only userspace is switchable. A change to the early UI or protocol
  # needs a new paired image. Keep bootstrap tools reachable through GC.
  system.systemBuilderCommands = ''
    echo 'oriole-v1 ${orioleUi}' > "$out/oriole-abi"
  '';
  system.extraDependencies = [
    orioleUi pkgs.busybox pkgs.curlMinimal.bin pkgs.dropbear
    pkgs.wpa_supplicant pkgs.wireless-regdb
  ];
  system.build.installBootLoader = lib.mkForce (pkgs.writeShellScript "oriole-no-flash" ''
    test -f "$1/oriole-abi"
  '');

  # Killing the UI during a switch would take the watchdog and SSH down.
  systemd.services.oriole-ui.restartIfChanged = false;
  systemd.services.oriole-switch = {
    description = "Activate signed Oriole system generations";
    wantedBy = [ "multi-user.target" ];
    after = [ "oriole-check.service" ];
    requires = [ "oriole-check.service" ];
    unitConfig.ConditionPathExists = "/deploy-signers";
    restartIfChanged = false;
    path = [ config.nix.package pkgs.openssh pkgs.systemd pkgs.coreutils pkgs.nixos-rebuild ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${python}/bin/python3 -I -u ${./activate.py} serve";
      UMask = "0077";
      Restart = "on-failure";
      RestartSec = 3;
      StandardError = "kmsg";
      StandardOutput = "kmsg";
    };
  };
}
