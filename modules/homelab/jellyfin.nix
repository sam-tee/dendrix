{
  flake.modules.nixos.jellyfin = {config, ...}: let
    inherit (config.homelab) group user dataDir;
  in {
    users.users.${user}.extraGroups = ["video" "render"];
    services.jellyfin = {
      enable = true;
      inherit group user;
      dataDir = "${dataDir}/jellyfin";
      cacheDir = "${dataDir}/jellyfin/cache";
    };
  };
}
