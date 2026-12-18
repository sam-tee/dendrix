{self, ...}: let
  mkArrModule = name: {config, ...}: let
    inherit (self.services.${name}) port;
    ip = config.homelab.machineIP;
  in {
    systemd.services.${name}.waitForTailscaleIP = true;
    services.${name} = {
      enable = true;
      inherit (config.homelab) group user;
      settings =
        if name == "bazarr"
        then {general = {inherit ip port;};}
        else {
          server = {
            inherit port;
            bindAddress = ip;
          };
        };
    };
  };
in {
  flake.modules.nixos = {
    bazarr = mkArrModule "bazarr";
    radarr = mkArrModule "radarr";
    sonarr = mkArrModule "sonarr";
    lidarr = mkArrModule "lidarr";
  };
}
