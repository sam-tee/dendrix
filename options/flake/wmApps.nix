{lib, ...}: let
  inherit (lib) literalExpression mkOption;
  inherit (lib.types) attrsOf bool functionTo ints listOf nullOr package str strMatching submodule;
in {
  options.flake.wmApps = mkOption {
    type = attrsOf (submodule {
      options = {
        hotkey = mkOption {
          type = nullOr (strMatching "((shift|ctrl|alt|cmd)-)*[a-z0-9]+");
          default = null;
          example = "shift-s";
          description = ''
            Key that launches the app together with the window manager's super
            modifier, in teacup's syntax: lowercase modifiers and key joined by
            `-`, with keys named `enter`, `space`, `comma` and so on.
          '';
        };
        workspace = mkOption {
          type = nullOr (ints.between 1 9);
          default = null;
          description = "Workspace the app's windows open on.";
        };
        dock = mkOption {
          type = bool;
          default = false;
          description = "Pin the app to the macOS Dock (and the GNOME dock), ordered by {option}`workspace`.";
        };
        darwin = mkOption {
          type = nullOr (submodule {
            options = {
              bundleId = mkOption {
                type = str;
                example = "com.mitchellh.ghostty";
                description = "Bundle identifier, used to launch the app and to match its windows.";
              };
              app = mkOption {
                type = nullOr (functionTo str);
                default = null;
                example = literalExpression ''{pkgs, ...}: "''${pkgs.zed-editor}/Applications/Zed.app"'';
                description = "Path of the `.app` bundle, from the darwin module's `config` and `pkgs`. Needed for {option}`dock`.";
              };
              package = mkOption {
                type = nullOr (functionTo (nullOr package));
                default = null;
                example = literalExpression "{pkgs, ...}: pkgs.ghostty-bin";
                description = ''
                  Package to install on macOS hosts with a window manager, from the
                  module's `config` and `pkgs`. Skipped when it isn't available
                  on the host's platform, or when the function returns null.
                '';
              };
            };
          });
          default = null;
          description = "How to find the app on macOS. Null leaves it out there.";
        };
        linux = mkOption {
          type = nullOr (submodule {
            options = {
              appId = mkOption {
                type = str;
                example = "com.mitchellh.ghostty";
                description = "Wayland app ID (or X11 class), as a regular expression matching the whole ID.";
              };
              command = mkOption {
                type = str;
                example = "ghostty";
                description = "Shell command that launches the app.";
              };
              desktopId = mkOption {
                type = nullOr str;
                default = null;
                example = "com.mitchellh.ghostty.desktop";
                description = "Desktop entry the app installs, for docks and default applications.";
              };
              mimeTypes = mkOption {
                type = listOf str;
                default = [];
                example = ["inode/directory"];
                description = "MIME types the app opens by default. Needs {option}`desktopId`.";
              };
              package = mkOption {
                type = nullOr (functionTo (nullOr package));
                default = null;
                example = literalExpression "{pkgs, ...}: pkgs.ghostty";
                description = ''
                  Package to install on Linux hosts with a window manager, from the
                  module's `config` and `pkgs`. Skipped when it isn't available
                  on the host's platform, or when the function returns null.
                '';
              };
            };
          });
          default = null;
          description = "How to find the app on Linux. Null leaves it out there.";
        };
      };
    });
    default = {};
    description = ''
      Apps every window manager knows about: their packages, launch hotkeys,
      the workspace they open on and whether they sit in the Dock. The single
      source of truth for teacup on macOS and umbriel on Linux.
    '';
  };
}
