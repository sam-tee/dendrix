{lib, ...}: let
  inherit (lib) concatStringsSep mkOption;
  inherit (lib.types) attrsOf strMatching;
  actions = [
    "focus-(left|right|up|down)"
    "move-(left|right|up|down)"
    "centre"
    "cycle-width"
    "toggle-full-width"
    "fullscreen"
    "toggle-float"
    "consume"
    "expel"
    "(workspace|move-to-workspace) ([1-9]|1[0-9])"
    "workspace-previous"
    "focus-display-next"
    "move-to-display-next"
    "close"
    "quit"
    "launcher"
    "control-centre"
    "settings"
    "clipboard"
    "screenshot"
  ];
in {
  options.flake.wmKeys = mkOption {
    type = attrsOf (strMatching "(${concatStringsSep "|" actions})");
    default = {};
    example = {
      h = "focus-left";
      shift-1 = "move-to-workspace 1";
    };
    description = ''
      Window manager keys shared by every window manager, keyed by the key
      pressed with the super modifier in teacup's syntax (see
      {option}`flake.wmApps.<name>.hotkey`). Window managers skip actions they
      have no equivalent for, such as teacup with the noctalia panels.
    '';
  };
}
