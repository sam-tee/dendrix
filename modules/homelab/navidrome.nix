{self, ...}: {
  flake.modules.nixos.navidrome = {config, ...}: let
    inherit (config.homelab) group user dataDir machineIP;
  in {
    services.navidrome = {
      enable = true;
      inherit group user;
      settings = {
        Port = self.services.navidrome.port;
        Address = machineIP;
        MusicFolder = "${dataDir}/media/music";
        DataFolder = "${dataDir}/navidrome";
      };
    };
    systemd.services.navidrome.waitForTailscaleIP = true;
  };
}
