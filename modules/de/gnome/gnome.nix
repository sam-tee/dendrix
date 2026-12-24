{self, ...}: {
  flake.modules.nixos.gnome = {
    config,
    lib,
    pkgs,
    username,
    ...
  }: let
    inherit (lib) attrNames attrValues concatLists concatStrings elem filter filterAttrs foldl' genAttrs init last listToAttrs mapAttrs mapAttrs' mapAttrsToList mkForce mkIf mkWmBinds nameValuePair range recursiveUpdate singleton sortOn splitString uniqueListToAttrs versions zipAttrsWith;
    inherit (lib.gvariant) mkEmptyArray mkInt32 mkTuple type;

    wmKeybindings = "org/gnome/desktop/wm/keybindings";
    mutterKeybindings = "org/gnome/mutter/keybindings";
    shellKeybindings = "org/gnome/shell/keybindings";
    mediaKeys = "org/gnome/settings-daemon/plugins/media-keys";
    dashToDock = "org/gnome/shell/extensions/dash-to-dock";

    modifierNames = {
      shift = "<Shift>";
      ctrl = "<Control>";
      alt = "<Alt>";
      cmd = "";
    };
    # Above_Tab is mutter's name for whichever key sits above Tab, so it
    # follows the layout where grave would not.
    keyNames = {
      enter = "Return";
      backtick = "Above_Tab";
      tab = "Tab";
      escape = "Escape";
      left = "Left";
      right = "Right";
      up = "Up";
      down = "Down";
    };
    toAccelerator = combo: let
      parts = splitString "-" combo;
      key = last parts;
    in
      "<Super>" + concatStrings (map (modifier: modifierNames.${modifier}) (init parts)) + keyNames.${key} or key;

    setting = dir: key: {inherit dir key;};
    wmBinds = mkWmBinds {
      wm = "gnome";
      partial = true;
      # GNOME has no directional focus, so up and down step through the one
      # app per workspace. They map to left/right because gnome-shell keeps
      # workspaces in a single row and ignores its own up/down bindings there.
      commands = {
        focus-up = setting wmKeybindings "switch-to-workspace-left";
        focus-down = setting wmKeybindings "switch-to-workspace-right";
        move-up = setting wmKeybindings "move-to-workspace-left";
        move-down = setting wmKeybindings "move-to-workspace-right";
        toggle-full-width = setting wmKeybindings "toggle-maximized";
        fullscreen = setting wmKeybindings "toggle-fullscreen";
        workspace = i: setting wmKeybindings "switch-to-workspace-${i}";
        move-to-workspace = i: setting wmKeybindings "move-to-workspace-${i}";
        move-to-display-next = setting wmKeybindings "move-to-monitor-right";
        close = setting wmKeybindings "close";
        quit = setting mediaKeys "logout";
        launcher = setting shellKeybindings "toggle-application-view";
        control-centre = setting shellKeybindings "toggle-quick-settings";
        settings = setting mediaKeys "control-center";
        screenshot = setting shellKeybindings "show-screenshot-ui";
        clipboard = setting "org/gnome/shell/extensions/clipboard-indicator" "toggle-menu";
      };
    };

    # Nautilus backs GNOME's file search, previews and "show in folder", so it
    # stands in for the shared file manager here.
    nautilus = {
      appId = "org.gnome.Nautilus";
      command = "nautilus --new-window";
      desktopId = "org.gnome.Nautilus.desktop";
      mimeTypes = ["inode/directory"];
      package = {pkgs, ...}: pkgs.nautilus;
    };
    gnomeApps =
      self.wmApps
      // {
        files =
          self.wmApps.files
          // {
            dock = true;
            linux = nautilus;
          };
      };
    linuxApps = filterAttrs (_: app: app.linux != null) gnomeApps;
    apps = filterAttrs (_: app: app.hotkey != null) linuxApps;
    pins =
      linuxApps
      |> filterAttrs (_: app: app.workspace != null)
      |> mapAttrsToList (_: app: {
        inherit (app) workspace;
        inherit (app.linux) appId;
      });
    appBinds = apps |> mapAttrsToList (name: app: nameValuePair app.hotkey name);
    gnomeBinds =
      wmBinds
      # Pairs with GNOME's default Super+Shift+Left.
      ++ [(nameValuePair "shift-right" (setting wmKeybindings "move-to-monitor-right"))];
    takenAccelerators =
      uniqueListToAttrs "gnome keys" (appBinds ++ gnomeBinds)
      |> attrNames
      |> map toAccelerator;

    boundSettings =
      gnomeBinds
      |> map ({
        name,
        value,
      }: {${value.dir}.${value.key} = [(toAccelerator name)];})
      |> zipAttrsWith (_: zipAttrsWith (_: concatLists));

    # GNOME's own Super shortcuts (as shipped in 51) that a wmKeys or app
    # hotkey could shadow; only the colliding accelerators are dropped.
    builtinShortcuts = {
      ${wmKeybindings} = {
        minimize = ["<Super>h"];
        maximize = ["<Super>Up"];
        unmaximize = ["<Super>Down" "<Alt>F5"];
        switch-applications = ["<Super>Tab" "<Alt>Tab"];
        switch-applications-backward = ["<Super><Shift>Tab" "<Shift><Alt>Tab"];
        switch-group = ["<Super>Above_Tab" "<Alt>Above_Tab"];
        switch-input-source = ["<Super>space" "XF86Keyboard"];
        move-to-monitor-left = ["<Super><Shift>Left"];
        move-to-monitor-right = ["<Super><Shift>Right"];
        move-to-monitor-up = ["<Super><Shift>Up"];
        move-to-monitor-down = ["<Super><Shift>Down"];
      };
      ${mutterKeybindings} = {
        toggle-tiled-left = ["<Super>Left"];
        toggle-tiled-right = ["<Super>Right"];
        cancel-input-capture = ["<Super><Shift>Escape"];
      };
      ${shellKeybindings} =
        {
          toggle-message-tray = ["<Super>v" "<Super>m"];
          toggle-quick-settings = ["<Super>s"];
        }
        // (range 1 9
          |> map (i: nameValuePair "switch-to-application-${toString i}" ["<Super>${toString i}"])
          |> listToAttrs);
      ${mediaKeys}.screensaver = ["<Super>l"];
      ${dashToDock}.shortcut = ["<Super>q"];
    };
    unusedBuiltins.${wmKeybindings} =
      genAttrs ["minimize" "unmaximize" "switch-group" "switch-group-backward"] (_: mkEmptyArray type.string);
    unshadowedBuiltins =
      builtinShortcuts
      |> mapAttrs (_:
        mapAttrs (_: accelerators: let
          kept = filter (accelerator: !elem accelerator takenAccelerators) accelerators;
        in
          if kept == []
          then mkEmptyArray type.string
          else kept));

    wallpaper = "file://${self.cosmetic.bgFile}";

    customKeybinding = name: "${mediaKeys}/custom-keybindings/${name}";
    appSettings =
      apps
      |> mapAttrs' (name: app:
        nameValuePair (customKeybinding name) {
          inherit name;
          inherit (app.linux) command;
          binding = toAccelerator app.hotkey;
        })
      |> recursiveUpdate {${mediaKeys}.custom-keybindings = attrNames apps |> map (name: "/${customKeybinding name}/");};

    dockApps =
      linuxApps
      |> attrValues
      |> filter (app: app.dock && app.linux.desktopId != null)
      |> sortOn (app:
        if app.workspace == null
        then 10
        else app.workspace)
      |> map (app: app.linux.desktopId);

    extensionUuid = "app-placement@dendrix";
    appPlacement = pkgs.runCommand "gnome-shell-extension-app-placement" {} ''
      dir=$out/share/gnome-shell/extensions/${extensionUuid}
      mkdir -p $dir
      cp ${./_app-placement/extension.js} $dir/extension.js
      cp ${pkgs.writeText "metadata.json" (builtins.toJSON {
        uuid = extensionUuid;
        name = "App placement";
        description = "Maximises new app windows, opens pinned apps on their workspace, and closes the focused window on a four-finger swipe down.";
        shell-version = [(versions.major pkgs.gnome-shell.version)];
      })} $dir/metadata.json
      cp ${pkgs.writeText "pins.json" (builtins.toJSON pins)} $dir/pins.json
    '';
  in {
    imports = [self.modules.nixos.wmApps];
    services = {
      displayManager = {
        gdm.enable = true;
        # The LUKS passphrase at boot already proves who is at the device.
        autoLogin = mkIf (config.nura.disk.encrypt or false) {
          enable = true;
          user = username;
        };
      };
      desktopManager.gnome.enable = true;
      gnome = {
        core-apps.enable = false;
        # programs.ssh.startAgent (zsh module) already provides the agent.
        gcr-ssh-agent.enable = false;
        sushi.enable = true;
      };
    };
    # GDM autologin races getty on tty1 and can drop back to the greeter.
    systemd.services = mkIf config.services.displayManager.autoLogin.enable {
      "getty@tty1".enable = false;
      "autovt@tty1".enable = false;
    };
    hardware.sensor.iio.enable = true;
    programs.gnome-disks.enable = true;
    xdg.mime.defaultApplications."inode/directory" = mkForce nautilus.desktopId;
    environment = {
      systemPackages = [
        appPlacement
        pkgs.baobab
        pkgs.nautilus
        pkgs.gnome-system-monitor
        pkgs.gnomeExtensions.clipboard-indicator
        pkgs.gnomeExtensions.dash-to-dock
      ];
      # xdg-user-dirs would create Desktop, Music, Pictures and the rest on
      # every login; user-dirs.dirs below only names the wanted ones.
      gnome.excludePackages = with pkgs; [
        gnome-tour
        gnome-user-docs
        xdg-user-dirs
        xdg-user-dirs-gtk
      ];
    };
    xdg.terminal-exec = {
      enable = true;
      settings.default = [self.wmApps.terminal.linux.desktopId];
    };
    # Pictures points at Downloads because GNOME saves screenshots to
    # Pictures/Screenshots.
    hjem.extraModules = singleton {
      xdg.config.files."user-dirs.dirs".text = ''
        XDG_DESKTOP_DIR="$HOME"
        XDG_DOCUMENTS_DIR="$HOME/Documents"
        XDG_DOWNLOAD_DIR="$HOME/Downloads"
        XDG_MUSIC_DIR="$HOME"
        XDG_PICTURES_DIR="$HOME/Downloads"
        XDG_PROJECTS_DIR="$HOME/Projects"
        XDG_PUBLICSHARE_DIR="$HOME"
        XDG_TEMPLATES_DIR="$HOME"
        XDG_VIDEOS_DIR="$HOME"
      '';
    };
    programs.dconf.profiles.user.databases = [
      {
        settings = foldl' recursiveUpdate {} [
          unshadowedBuiltins
          unusedBuiltins
          boundSettings
          appSettings
          {
            "org/gnome/shell" = {
              enabled-extensions = [
                extensionUuid
                pkgs.gnomeExtensions.clipboard-indicator.extensionUuid
                pkgs.gnomeExtensions.dash-to-dock.extensionUuid
              ];
              favorite-apps = dockApps;
            };
            ${dashToDock} = {
              intellihide = true;
              intellihide-mode = "ALL_WINDOWS";
              disable-overview-on-startup = true;
              hot-keys = false;
              show-trash = false;
              show-mounts = false;
              dash-max-icon-size = mkInt32 56;
            };
            "org/gnome/desktop/interface" = {
              enable-animations = false;
              show-battery-percentage = true;
            };
            "org/gnome/desktop/background" = {
              picture-uri = wallpaper;
              picture-uri-dark = wallpaper;
              picture-options = "zoom";
            };
            "org/gnome/desktop/screensaver".picture-uri = wallpaper;
            "org/gnome/desktop/wm/preferences".num-workspaces = mkInt32 10;
            "org/gnome/mutter" = {
              dynamic-workspaces = false;
              edge-tiling = true;
              experimental-features = ["scale-monitor-framebuffer" "xwayland-native-scaling"];
            };
            "org/gnome/desktop/input-sources" = {
              sources = [(mkTuple ["xkb" "gb"])];
              xkb-options = ["caps:escape"];
            };
          }
        ];
      }
    ];
  };
}
