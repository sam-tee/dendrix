{
  lib,
  moduleWithSystem,
  self,
  ...
}: let
  inherit (lib) mkAfter singleton;
in {
  flake.modules = let
    hyprgrass = pkgs: (pkgs.callPackage ./_hyprgrass.nix {});
  in {
    nixos.hyprTouch = moduleWithSystem ({inputs', ...}: {pkgs, ...}: {
      imports = [self.modules.nixos.hyprland];
      # noctalia greeter has no osk so use gdm for login instead
      services.displayManager = {
        gdm.enable = true;
        noctalia-greeter.enable = false;
      };
      hardware.sensor.iio.enable = true;
      # lock-screen OSK from https://github.com/noctalia-dev/noctalia/pull/5233; drop once merged
      programs.noctalia.package = pkgs.noctalia.overrideAttrs (old: {
        patches =
          (old.patches or [])
          ++ [
            (pkgs.fetchpatch {
              url = "https://github.com/noctalia-dev/noctalia/commit/cff0dd078972a4ef35abd4c79f18da7000c5431b.patch";
              excludes = ["docs/*"];
              hash = "sha256-pE6c+lR18yiH/vm6QXiFYNnKhjlePAsf0JMtm+0ZYd0=";
            })
          ];
      });
      environment.systemPackages = [
        pkgs.wvkbd
        inputs'.iio-hyprland.packages.default
        (hyprgrass pkgs)
      ];
      hjem.extraModules = singleton self.modules.hjem.hyprTouch;
    });
    hjem.hyprTouch = {pkgs, ...}: {
      xdg.config.files."hypr/hyprland.lua".text = mkAfter ''
        hl.on("hyprland.start", function()
          hl.exec_cmd("wvkbd-mobintl")
          hl.exec_cmd("hyprctl plugin load ${hyprgrass pkgs}/lib/libhyprgrass.so")
        end)

        hl.config({
          cursor = {no_hardware_cursors = true,},
          plugin = {
            hyprgrass = {
              sensitivity = 3.0,
              resize_on_border_long_press = true,
            },
          },
        })

        hl.plugin.hyprgrass.gesture({
          pattern = {kind = "swipe", fingers = 3, direction = "horizontal"},
          action = "workspace",
        })

        hl.plugin.hyprgrass.bind({
          pattern = {kind = "edge", origin = "down", direction = "up"},
          action = hl.dsp.exec_cmd("kill -34 $(ps -C wvkbd-mobintl)"),
        })
        hl.plugin.hyprgrass.bind({
          pattern = {kind = "edge", origin = "top", direction = "down"},
          action = hl.dsp.exec_cmd(noct .. " panel-toggle launcher"),
        })
        hl.plugin.hyprgrass.gesture({
          pattern = {kind = "swipe", fingers = 3, direction = "up"},
          action = "fullscreen"
        })
        hl.plugin.hyprgrass.bind({
          pattern = {kind = "swipe", fingers = 4, direction = "down"},
          action = hl.dsp.window.close(),
        })
      '';
    };
  };
}
