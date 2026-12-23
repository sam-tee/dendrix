{self, ...}: {
  flake.modules.nixos.umbriel = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) concatStringsSep filterAttrs head imap0 init last listToAttrs mapAttrs mapAttrsToList mkWmBinds nameValuePair optionalAttrs optionals range singleton splitString tail toSentenceCase uniqueListToAttrs;
    linuxApps = filterAttrs (_: app: app.linux != null) self.wmApps;
    inherit (config.wm) outputs;
    noct = "noctalia msg";

    modifierNames = {
      shift = "Shift";
      ctrl = "Ctrl";
      alt = "Alt";
      cmd = "Super";
    };
    keyNames = {
      enter = "Return";
      backtick = "grave";
    };
    toUmbrielKey = combo: let
      parts = splitString "-" combo;
      key = last parts;
    in
      ["Mod"]
      ++ map (modifier: modifierNames.${modifier}) (init parts) ++ [(keyNames.${key} or (toSentenceCase key))]
      |> concatStringsSep "+";
    once = action: {
      inherit action;
      repeat = false;
    };
    appBinds =
      linuxApps
      |> filterAttrs (_: app: app.hotkey != null)
      |> mapAttrsToList (_: app: nameValuePair app.hotkey (once "spawn ${app.linux.command}"));
    wmBinds = mkWmBinds {
      wm = "umbriel";
      commands =
        {
          focus-left = "window-focus-left";
          focus-right = "window-focus-right";
          focus-up = "window-focus-up";
          focus-down = "window-focus-down";
          move-left = "column-move-left";
          move-right = "column-move-right";
          move-up = "window-move-up";
          move-down = "window-move-down";
          centre = "column-center";
          cycle-width = "window-cycle-primary-extent";
          toggle-full-width = once "window-toggle-maximize";
          fullscreen = once "window-toggle-fullscreen";
          toggle-float = once "window-toggle-floating";
          consume = "window-consume-from-right";
          expel = "window-consume-or-expel-right";
          workspace = i: once "workspace-switch ${i}";
          move-to-workspace = i: once "window-move-to-workspace ${i}";
          workspace-previous = once "workspace-focus-last";
          focus-display-next = once "output-focus-next";
          move-to-display-next = once "window-move-to-output-next";
          close = once "window-close";
          quit = once "session-quit";
        }
        // mapAttrs (_: message: once "spawn ${noct} ${message}") self.noctaliaMessages;
    };
    mediaBinds =
      {
        XF86AudioRaiseVolume = "volume-up";
        XF86AudioLowerVolume = "volume-down";
        XF86AudioMute = "volume-mute";
        XF86AudioPlay = "media toggle";
        XF86AudioNext = "media next";
        XF86AudioPrev = "media previous";
        XF86MonBrightnessUp = "brightness-up";
        XF86MonBrightnessDown = "brightness-down";
      }
      |> mapAttrsToList (key: action:
        nameValuePair key {
          action = "spawn ${noct} ${action}";
          allow_when_locked = true;
        });
  in {
    imports = [
      {
        key = "dendrix#nixos.wm";
        imports = [self.modules.nixos.wm];
      }
    ];
    programs.umbriel = {
      enable = true;
      settings = {
        input = {
          keyboard = {
            layout = "gb";
            options = "caps:escape";
          };
          touchpad.natural_scroll = true;
          focus.follows_mouse = "sloppy";
          cursor.follows_focus = true;
        };
        layout = {
          gap = 0;
          extent_presets = [0.5];
          scrolling.default_extent_fraction = 0.5;
        };
        output = optionalAttrs (outputs != []) (
          {${head outputs}.workspaces = range 1 9 |> map toString;}
          // (tail outputs
            |> imap0 (i: name: nameValuePair name {workspaces = [(toString (10 + i))];})
            |> listToAttrs)
        );
        workspace = optionals (outputs == []) (range 1 10
          |> map (i: {
            name = toString i;
            persistent = false;
          }));
        # Defining any keybind drops all of umbriel's built-in ones.
        keybinds =
          (appBinds ++ wmBinds |> map (bind: bind // {name = toUmbrielKey bind.name;}))
          ++ mediaBinds
          |> uniqueListToAttrs "umbriel keybinds";
        window_rule =
          (linuxApps
            |> filterAttrs (_: app: app.workspace != null)
            |> mapAttrsToList (_: app: {
              match.app_id = "^${app.linux.appId}$";
              default_workspace = toString app.workspace;
            }))
          ++ [
            {
              match.title = "^(Picture-in-[Pp]icture)$";
              default_floating = true;
              default_pinned = true;
              default_floating_size_px = {
                width = 368;
                height = 207;
              };
              default_position = {
                x = 0;
                y = 0;
                anchor = "bottom_right";
              };
            }
            {
              match.app_id = "^dev.noctalia.Noctalia$";
              default_floating = true;
            }
          ];
      };
    };
    hjem.extraModules = singleton {
      xdg.config.files."umbriel/config.toml".source =
        (pkgs.formats.toml {}).generate "umbriel-config.toml" config.programs.umbriel.settings;
    };
  };
}
