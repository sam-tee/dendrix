{self, ...}: {
  flake.modules.nixos.share = {config, ...}: let
    inherit (config.homelab) dataDir group user;
    inherit (self.services.share) fqdn zone;
    shareRoot = "${dataDir}/share";
    siteRoot = "${dataDir}/www";
  in {
    systemd.tmpfiles.rules = [
      "d ${shareRoot} 0755 ${user} ${group} - -"
    ];

    services.caddy = {
      enable = true;
      inherit group user;
      virtualHosts."${fqdn}" = {
        useACMEHost = self.domains.${zone};
        # Shared pages link the site's favicon, but the site itself is tailnet-only.
        extraConfig = ''
          encode zstd gzip
          handle /favicon.svg {
            root * ${siteRoot}
            file_server
          }
          handle {
            root * ${shareRoot}
            file_server
          }
        '';
      };
    };
  };
}
