{ config, lib, pkgs, orioleLayoutCheck, ... }:
let
  inherit (lib) mkOption types;
  color = types.strMatching "[0-9A-Fa-f]{6}";
  screen = types.submodule {
    options = {
      background = mkOption { type = color; };
      widgets = mkOption {
        type = types.listOf (types.submodule {
          options = {
            kind = mkOption { type = types.strMatching "[a-zA-Z0-9]+"; };
            bounds = mkOption {
              type = types.addCheck (types.listOf (types.ints.between 0 2400)) (v: builtins.length v == 4);
            };
            size = mkOption { type = types.enum [ 30 38 44 64 108 ]; default = 30; };
            radius = mkOption { type = types.ints.between 0 540; default = 0; };
            fg = mkOption { type = color; default = "F3FFF9"; };
            bg = mkOption { type = types.nullOr color; default = null; };
            text = mkOption { type = types.strMatching "[ -~]{0,48}"; default = ""; };
          };
        });
      };
    };
  };
  cfg = config.oriole.ui;
  encode = page:
    let
      line = w: lib.concatStringsSep " " (map toString (
        [ w.kind ] ++ w.bounds ++ [ w.radius w.size w.fg (if w.bg == null then "-" else w.bg) ]
      )) + "|" + w.text;
    in lib.concatStringsSep "\n" ([ page.background ] ++ map line page.widgets) + "\n";
  raw = pkgs.writeText "oriole-layout" ("oriole-1\n" + encode cfg.launcher + "--\n" + encode cfg.lockscreen);
in {
  options.oriole.ui = {
    launcher = mkOption { type = screen; };
    lockscreen = mkOption { type = screen; };
  };
  config.environment.etc."oriole/layout".source = pkgs.runCommand "oriole-validated-layout" {} ''
    ${orioleLayoutCheck}/bin/oriole-check-layout ${raw}
    cp ${raw} "$out"
  '';
}
