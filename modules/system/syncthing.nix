{
  self,
  lib,
  ...
}: let
  inherit (self) domain tailnet;
  inherit (lib) elem filter filterAttrs mapAttrs mapAttrs' mkTsIp nameValuePair;
  devices =
    self.hosts
    |> filterAttrs (_: value: (value.syncID or "") != "")
    |> builtins.mapAttrs (_: value: {
      id = value.syncID;
    });
  allDevices =
    self.hosts
    |> filterAttrs (_: value: (value.syncID or "") != "")
    |> builtins.attrNames;
  allFolders = {
    project_data = {
      path = "~/data";
      devices = ["a3" "duet" "oracle" "u410"];
    };
    site = {
      path = "~/site";
      devices = allDevices;
    };
    books = {
      path = "~/books";
      devices = ["a3" "duet" "mba" "oracle" "s340" "u410"];
    };
    calibre_config = {
      path = "~/.config/calibre";
      devices = ["a3" "mba" "oracle" "s340" "u410"];
    };
    Documents = {
      path = "~/Documents";
      devices = allDevices;
    };
  };
in {
  flake.modules = {
    darwin.default = {pkgs, ...}: {
      imports = [self.modules.generic.syncthing];
      # The default fixup strips and ad-hoc re-signs the binaries, dropping
      # upstream's Developer ID signature that the firewall and TCC key on.
      environment.systemPackages = [(pkgs.syncthing-macos.overrideAttrs {dontFixup = true;})];
      services.syncthing.executable = "/Applications/Nix Apps/Syncthing.app/Contents/Resources/syncthing/syncthing";
    };
    generic.syncthing = {
      config,
      username,
      ...
    }: let
      attrs =
        config.homelab or {
          user = username;
          group = "media";
          dataDir = config.users.users.${username}.home;
          machineIP = mkTsIp hostName;
        };
      inherit (attrs) group user dataDir machineIP;
      inherit (config.networking) hostName;
      folders =
        allFolders
        |> filterAttrs (_: v: elem hostName v.devices)
        |> mapAttrs (_: folder: folder // {devices = filter (d: devices ? ${d} || !(self.hosts ? ${d})) folder.devices;});
    in {
      sops.secrets."syncPwd".owner = user;
      services.syncthing = {
        enable = true;
        inherit user group dataDir;
        guiAddress = "${machineIP}:8384";
        guiPasswordFile = config.sops.secrets."syncPwd".path;
        settings = {
          gui.user = "sam";
          inherit devices folders;
        };
      };
    };
    nixos = {
      default = {
        imports = [self.modules.generic.syncthing];
        systemd.services.syncthing.waitForTailscaleIP = true;
      };
      caddy = _: {
        services.caddy.virtualHosts =
          devices
          |> mapAttrs' (hostname: _:
            nameValuePair "${hostname}.${domain}" {
              useACMEHost = domain;
              extraConfig = ''
                reverse_proxy http://${hostname}.${tailnet}:8384
              '';
            });
      };
    };
  };
}
