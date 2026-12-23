{lib, ...}: let
  inherit (lib) listToAttrs nameValuePair range;
  workspaceKeys = prefix: action:
    range 1 9
    |> map (i: nameValuePair "${prefix}${toString i}" "${action} ${toString i}")
    |> listToAttrs;
in {
  flake.wmKeys =
    {
      h = "focus-left";
      j = "focus-down";
      k = "focus-up";
      l = "focus-right";
      left = "focus-left";
      down = "focus-down";
      up = "focus-up";
      right = "focus-right";
      shift-h = "move-left";
      shift-j = "move-down";
      shift-k = "move-up";
      shift-l = "move-right";
      shift-left = "move-left";
      shift-down = "move-down";
      shift-up = "move-up";
      shift-right = "move-right";
      m = "centre";
      r = "cycle-width";
      f = "toggle-full-width";
      shift-f = "fullscreen";
      v = "toggle-float";
      period = "consume";
      comma = "expel";
      backtick = "workspace-previous";
      tab = "focus-display-next";
      shift-tab = "move-to-display-next";
      q = "close";
      shift-escape = "quit";
      space = "launcher";
      s = "control-centre";
      shift-comma = "settings";
      shift-v = "clipboard";
      shift-s = "screenshot";
    }
    // workspaceKeys "" "workspace"
    // workspaceKeys "shift-" "move-to-workspace"
    // {
      "0" = "workspace 10";
      shift-0 = "move-to-workspace 10";
    };
}
