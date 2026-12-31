{self, ...}: {
  flake.modules.nixos.vaultwarden = {config, ...}: let
    inherit (config.homelab) caddyIP email dataDir machineIP;
    inherit (email) from host user;
    inherit (self.services.vaultwarden) fqdn port;
  in {
    homelab.backup.vaultwarden = let
      inherit (config.services.vaultwarden) backupDir;
    in {
      state = [backupDir];
      dumps = ["${backupDir}/db.sqlite3"];
    };
    sops.secrets."vaultwarden.env".owner = "vaultwarden";
    services.vaultwarden = {
      enable = true;
      backupDir = "${dataDir}/vaultwarden/backup";
      environmentFile = config.sops.secrets."vaultwarden.env".path;
      config = {
        DOMAIN = "https://${fqdn}";
        SIGNUPS_ALLOWED = false;
        INVITATIONS_ALLOWED = true;
        IP_HEADER = "X-Forwarded-For";
        IP_HEADER_TRUSTED_PROXIES = caddyIP;
        ROCKET_ADDRESS = machineIP;
        ROCKET_PORT = port;
        SMTP_HOST = host;
        SMTP_FROM = from;
        SMTP_USERNAME = user;
        SMTP_PORT = 587;
        SMTP_SECURITY = "starttls";
      };
    };
    systemd.services.vaultwarden.waitForTailscaleIP = true;
  };
}
