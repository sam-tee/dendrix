{
  inputs,
  self,
  ...
}: {
  flake.modules.nixos.bookshelf = {config, ...}: let
    inherit (config.homelab) dataDir group machineIP user;
    inherit (config.services.bookshelf) backup stateDir;
  in {
    imports = [inputs.bookshelf.nixosModules.default];
    homelab.backup.bookshelf.dumps = [backup.path];
    sops.secrets."bookshelfPwd".restartUnits = ["bookshelf.service"];
    services.bookshelf = {
      enable = true;
      inherit group user;
      libraryPath = "${dataDir}/books";
      listenAddress = machineIP;
      inherit (self.services.bookshelf) port;
      passwordFile = config.sops.secrets."bookshelfPwd".path;
      backup.path = "${stateDir}/backup/bookshelf.db";
    };
    systemd.services.bookshelf.waitForTailscaleIP = true;
  };
}
