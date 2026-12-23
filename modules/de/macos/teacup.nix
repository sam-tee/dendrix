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
    inherit (lib) concatMap concatStringsSep filterAttrs mapAttrsToList mkWmBinds nameValuePair range seq uniqueListToAttrs;
    darwinApps = filterAttrs (_: app: app.darwin != null) self.wmApps;
    withSuper = map (bind: bind // {name = "super-${bind.name}";});
    keybinds =
      (darwinApps
        |> filterAttrs (_: app: app.hotkey != null)
        |> mapAttrsToList (_: app: nameValuePair app.hotkey "open -b ${app.darwin.bundleId}"))
      ++ [
        (nameValuePair "s" "screencapture -i -c")
        (nameValuePair "shift-s" "open -a Screenshot")
      ]
      |> withSuper;
    wmBindings =
      withSuper (mkWmBinds {
        wm = "teacup";
        partial = true;
        commands = {
          focus-left = "focus left";
          focus-right = "focus right";
          focus-up = "focus up";
          focus-down = "focus down";
          move-left = "swap left";
          move-right = "swap right";
          move-up = "swap up";
          move-down = "swap down";
          centre = "centre";
          cycle-width = "cycle-width";
          toggle-full-width = "toggle-full-width";
          fullscreen = "fill-screen";
          toggle-float = "toggle-float";
          consume = "consume";
          expel = "expel";
          workspace = i: "workspace ${i}";
          move-to-workspace = i: "move-to-workspace ${i}";
          workspace-previous = "workspace-previous";
          focus-display-next = "focus-display next";
          move-to-display-next = "move-to-display next";
        };
      })
      ++ concatMap ({
        name,
        value,
      }: [
        (nameValuePair "ctrl-${name}" "workspace ${value}")
        (nameValuePair "ctrl-shift-${name}" "move-to-workspace ${value}")
      ]) (map (i: nameValuePair (toString i) (toString i)) (range 1 9) ++ [(nameValuePair "0" "10")]);
    # teacup keeps app keybinds and wm bindings in separate tables, so check
    # them together for keys bound twice.
    allKeys = uniqueListToAttrs "teacup keys" (keybinds ++ wmBindings);
  in {
    imports = [inputs.teacup.darwinModules.default];
    services.teacup = {
      enable = true;
      settings = {
        keys.super = concatStringsSep "-" config.keybinds.super;
        keybinds = seq allKeys (uniqueListToAttrs "teacup keybinds" keybinds);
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
          bindings = uniqueListToAttrs "teacup wm bindings" wmBindings;
          rules =
            darwinApps
            |> filterAttrs (_: app: app.workspace != null)
            |> mapAttrsToList (_: app: {
              bundle = app.darwin.bundleId;
              inherit (app) workspace;
            });
        };
      };
    };
  };
}
