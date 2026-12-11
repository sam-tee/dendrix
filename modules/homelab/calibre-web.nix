{self, ...}: {
  flake.modules.nixos.calibre-web = {config, ...}: let
    inherit (config.homelab) group machineIP user dataDir;
  in {
    services.calibre-web = {
      enable = true;
      inherit group user;
      dataDir = "${dataDir}/calibre-web";
      listen = {
        ip = machineIP;
        inherit (self.services.calibre-web) port;
      };
      options = {
        calibreLibrary = "${dataDir}/books";
        enableBookConversion = true;
        enableBookUploading = true;
      };
    };
    systemd.services.calibre-web.waitForTailscaleIP = true;
    # Temporary: nixpkgs-unstable marks flask-wtf 1.3.0 broken with wtforms
    # 3.2.1 although it builds fine. Drop once NixOS/nixpkgs#599876 reaches
    # nixpkgs-unstable and the lock has been updated past it.
    nixpkgs.config.problems.handlers.flask-wtf.broken = "warn";
  };
}
