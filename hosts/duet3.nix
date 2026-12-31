{lib, ...}: let
  inherit (lib) mkAfter singleton;
  hostname = "duet3";
in {
  flake = {
    hosts.${hostname} = {
      username = "sam";
      system = "lenovo-wormdingler";
      hostType = "mobile";
      pubKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIL6mOpHficE7rnvg6pNw6SwSU39O2riglK511CGh5p+V";
      syncID = "KW3OQEA-FQNBVUG-IECVYON-3TGPGU5-YOFCGUB-C6KL2SL-BCYFYV7-VOUTKAO";
      tailscaleIP = "100.100.10.14";
      modules = ["gui" "gnome" "celluloid" "moonlight"];
    };

    modules.nixos."${hostname}Disko".nura.disk = {
      device = "/dev/disk/by-path/platform-7c4000.mmc";
      encrypt = true;
      rootFormat = "xfs";
    };

    modules.nixos.${hostname} = {
      services.logind.settings.Login = {
        HandlePowerKey = "suspend";
        HandlePowerKeyLongPress = "poweroff";
      };
      hjem.extraModules = singleton {
        xdg.config.files."hypr/hyprland.lua".text = mkAfter ''
          hl.monitor({output="DSI-1", mode="1200x2000@60", scale=1.6, transform=1})
          hl.device({name="hid-over-i2c-0603:604a",output="DSI-1"})
          hl.device({name="hid-over-i2c-0603:604a-stylus",output="DSI-1"})
          hl.config({
            input={
              tablet = {output="DSI-1", transform=1,},
              touchdevice = {output="DSI-1", transform=1,},
            },
          })
          hl.on("hyprland.start", function()
            hl.exec_cmd("iio-hyprland DSI-1 --transform 0,1,2,3")
          end)
        '';
      };
    };
  };
}
