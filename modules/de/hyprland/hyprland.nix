{
  lib,
  self,
  ...
}: let
  inherit (lib) concatStringsSep filterAttrs head imap0 init isAttrs last mapAttrs mapAttrsToList mkWmBinds nameValuePair range removePrefix splitString stringLength tail toUpper uniqueListToAttrs;
  inherit (self.cosmetic.theme) attrs defaultVariant;
  inherit (attrs.${defaultVariant}) base03;
  noHashBase03 = removePrefix "#" base03;
  linuxApps = filterAttrs (_: app: app.linux != null) self.wmApps;
  lua = builtins.toJSON;

  modifierNames = {
    shift = "SHIFT";
    ctrl = "CTRL";
    alt = "ALT";
    cmd = "SUPER";
  };
  keyNames = {
    enter = "return";
    backtick = "grave";
    tab = "Tab";
    escape = "Escape";
  };
  toHyprlandKey = combo: let
    parts = splitString "-" combo;
    key = last parts;
  in
    ["SUPER"]
    ++ map (modifier: modifierNames.${modifier}) (init parts)
    ++ [
      (keyNames.${
          key
        } or (
          if stringLength key == 1
          then toUpper key
          else key
        ))
    ]
    |> concatStringsSep " + ";
  repeating = dispatcher: {inherit dispatcher;};
  exec = command: "hl.dsp.exec_cmd(${lua command})";
  layoutMsg = message: "hl.dsp.layout(${lua message})";

  appBinds =
    linuxApps
    |> filterAttrs (_: app: app.hotkey != null)
    |> mapAttrsToList (_: app: nameValuePair app.hotkey (exec app.linux.command));
  wmBinds = mkWmBinds {
    wm = "Hyprland";
    commands =
      {
        focus-left = repeating ''hl.dsp.focus({ direction = "left" })'';
        focus-right = repeating ''hl.dsp.focus({ direction = "right" })'';
        focus-up = repeating ''hl.dsp.focus({ direction = "up" })'';
        focus-down = repeating ''hl.dsp.focus({ direction = "down" })'';
        move-left = repeating (layoutMsg "swapcol l");
        move-right = repeating (layoutMsg "swapcol r");
        move-up = repeating ''hl.dsp.window.move({ direction = "up" })'';
        move-down = repeating ''hl.dsp.window.move({ direction = "down" })'';
        centre = layoutMsg "center";
        cycle-width = layoutMsg "colresize +conf";
        toggle-full-width = ''hl.dsp.window.fullscreen({ mode = "maximized" })'';
        fullscreen = "hl.dsp.window.fullscreen()";
        toggle-float = ''hl.dsp.window.float({ action = "toggle" })'';
        consume = layoutMsg "consume";
        expel = layoutMsg "promote";
        workspace = i: "hl.dsp.focus({ workspace = ${i} })";
        move-to-workspace = i: "hl.dsp.window.move({ workspace = ${i} })";
        workspace-previous = ''hl.dsp.focus({ workspace = "previous" })'';
        focus-display-next = ''hl.dsp.focus({ monitor = "+1" })'';
        move-to-display-next = ''hl.dsp.window.move({ monitor = "+1" })'';
        close = "hl.dsp.window.close()";
        quit = "hl.dsp.exit()";
      }
      // mapAttrs (_: message: exec "noctalia msg ${message}") self.noctaliaMessages;
  };
  keyBinds =
    appBinds
    ++ wmBinds
    |> map (bind: bind // {name = toHyprlandKey bind.name;})
    |> uniqueListToAttrs "Hyprland keybinds"
    |> mapAttrsToList (key: bind:
      if isAttrs bind
      then "hl.bind(${lua key}, ${bind.dispatcher}, { repeating = true })"
      else "hl.bind(${lua key}, ${bind})")
    |> concatStringsSep "\n";
  appRules =
    linuxApps
    |> filterAttrs (_: app: app.workspace != null)
    |> mapAttrsToList (name: app: ''
      hl.window_rule({
        name = ${lua "wmApps-${name}"},
        match = { class = ${lua "^(${app.linux.appId})$"} },
        workspace = ${lua (toString app.workspace)},
      })'')
    |> concatStringsSep "\n";
in {
  flake.modules = {
    nixos.hyprland = {pkgs, ...}: {
      imports = [
        {
          key = "dendrix#nixos.wm";
          imports = [self.modules.nixos.wm];
        }
      ];
      hjem.extraModules = [self.modules.hjem.hyprland];
      programs.hyprland = {
        enable = true;
        withUWSM = true;
        xwayland.enable = true;
      };
      xdg.portal = {
        enable = true;
        extraPortals = with pkgs; [
          xdg-desktop-portal-termfilechooser
          xdg-desktop-portal-gtk
        ];
        config.common."org.freedesktop.impl.portal.FileChooser" = ["termfilechooser"];
      };
    };
    hjem.hyprland = {
      osConfig,
      pkgs,
      ...
    }: let
      inherit (osConfig.wm) outputs;
      workspaceRule = workspace: extra: "hl.workspace_rule(${lib.generators.toLua {} ({
          workspace = toString workspace;
          persistent = true;
        }
        // extra)})";
      workspaceRules =
        if outputs == []
        then map (i: workspaceRule i {}) (range 1 9)
        else
          map (i:
            workspaceRule i {
              monitor = head outputs;
              default = i == 1;
            }) (range 1 9)
          ++ imap0 (i: monitor:
            workspaceRule (10 + i) {
              inherit monitor;
              default = true;
            }) (tail outputs);
    in {
      xdg.config.files = {
        "xdg-desktop-portal-termfilechooser/config".text = ''
          [filechooser]
          cmd=${pkgs.xdg-desktop-portal-termfilechooser}/share/xdg-desktop-portal-termfilechooser/yazi-wrapper.sh
          default_dir=$HOME
          env=TERMCMD=ghostty --title="terminal-filechooser" -e
          open_mode=suggested
          save_mode=last
        '';
        "hypr/hyprland.lua".text = ''
          local noct = "noctalia msg"

          hl.config({
            general = {
              layout = "scrolling",
              border_size = 1,
              gaps_in = 0,
              gaps_out = 0,
              col = {
                active_border = "rgb(${noHashBase03})",
                inactive_border = "rgb(${noHashBase03})",
              },
            },
            scrolling = {
              column_width = 0.5,
              explicit_column_widths = "0.5",
              wrap_focus = false,
              wrap_swapcol = false,
            },
            animations = {enabled = false,},
            misc = {
              disable_hyprland_logo = true,
              disable_splash_rendering = true,
            },
            input = {
              kb_layout = "gb",
              kb_options = "caps:escape",
              touchpad = {natural_scroll = true,},
            },
          })

          ${concatStringsSep "\n" workspaceRules}

          hl.gesture({ fingers = 3, direction = "horizontal", action = "scroll_move" })
          hl.gesture({ fingers = 3, direction = "vertical", action = "workspace" })

          ${appRules}

          hl.window_rule({
            name = "browser-pip",
            match = { title = "^(Picture-in-[Pp]icture)$" },
            float = true,
            pin = true,
            size = "368 207",
            move = "(monitor_w-window_w) (monitor_h-window_h)",
          })
          hl.window_rule({
            name = "fullscreen inhibit idle",
            match = { class = ".*" },
            idle_inhibit = "fullscreen",
          })
          hl.window_rule({
            name = "gamescope",
            match = { class = "^(gamescope)$" },
            fullscreen = true,
            float = true,
          })

          ${keyBinds}

          hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
          hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })
          hl.bind("SUPER + ALT + mouse:272", hl.dsp.window.resize(), { mouse = true })

          hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(noct .. " volume-up"), { non_consuming = true })
          hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(noct .. " volume-down"), { non_consuming = true })
          hl.bind("XF86AudioMute", hl.dsp.exec_cmd(noct .. " volume-mute"), { non_consuming = true })
          hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd(noct .. " mic-mute"), { non_consuming = true })
          hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd(noct .. " brightness-up"), { non_consuming = true })
          hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(noct .. " brightness-down"), { non_consuming = true })
        '';
      };
    };
  };
}
