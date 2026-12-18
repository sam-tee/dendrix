{
  inputs,
  self,
  ...
}: {
  flake.modules.darwin.teacup = {
    config,
    lib,
    ...
  }: let
    inherit (lib) concatLists concatStringsSep listToAttrs mapAttrs' mapAttrsToList nameValuePair optionalAttrs range toInt;
    workspaceKeys = prefix: command:
      range 1 9
      |> map (i: nameValuePair "${prefix}-${toString i}" "${command} ${toString i}")
      |> listToAttrs;
  in {
    imports = [inputs.teacup.darwinModules.default];
    services.teacup = {
      enable = true;
      settings = {
        keys.super = concatStringsSep "-" config.keybinds.super;
        keybinds = mapAttrs' (key: nameValuePair "super-${key}") {
          enter = "open -a Ghostty";
          e = "open -a Finder";
          b = "open -a Helium";
          t = ''open -a "T3 Code (Beta)"'';
          z = "open -a Zed";
          s = "screencapture -i -c";
          shift-s = "open -a Screenshot";
        };
        clipboard = {
          hotkey = "ctrl-shift-v";
          search_mode = "fuzzy";
        };
        caps_lock = {
          enabled = true;
          tap = "escape";
          hold = "super";
        };
        wm = {
          width_presets = ["1/2"];
          bindings = workspaceKeys "ctrl" "workspace" // workspaceKeys "ctrl-shift" "move-to-workspace";
          rules =
            self.workspaceApps
            |> mapAttrsToList (workspace:
              map ({
                bundleId,
                titleRegex ? null,
              }:
                {
                  bundle = bundleId;
                  workspace = toInt workspace;
                }
                // optionalAttrs (titleRegex != null) {title = titleRegex;}))
            |> concatLists;
        };
      };
    };
  };
}
