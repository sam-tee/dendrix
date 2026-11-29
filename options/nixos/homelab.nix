{self, ...}: {
  flake.modules.nixos.server = {
    config,
    lib,
    ...
  }: let
    inherit (lib) mkOption mkTsIp;
    inherit (lib.types) attrsOf listOf path str submodule;
  in {
    options.homelab = {
      backup = mkOption {
        default = {};
        description = "Apps on this host that the backup host copies nightly into `<dataDir>/backups/<app>/{state,database}`.";
        type = attrsOf (submodule {
          options = {
            state = mkOption {
              type = listOf str;
              default = [];
              description = "Absolute paths mirrored into `state/`, keeping only the latest copy.";
            };
            databases = mkOption {
              type = listOf str;
              default = [];
              description = "PostgreSQL databases dumped nightly and kept as dated snapshots in `database/`.";
            };
            dumps = mkOption {
              type = listOf str;
              default = [];
              description = "Absolute paths of database dumps the app writes itself, kept as dated snapshots in `database/`.";
            };
          };
        });
      };
      user = mkOption {
        default = "media";
        type = str;
        description = "User to run the homelab services as";
      };
      group = mkOption {
        default = "media";
        type = str;
        description = "Group to run homelab as";
      };
      caddyIP = mkOption {
        default = mkTsIp self.services.caddy.host;
      };
      machineIP = mkOption {
        default = mkTsIp config.networking.hostName;
      };
      dataDir = mkOption {
        type = str;
        default = "/mnt/data";
        description = "Base directory to save data to";
      };
      email = {
        from = mkOption {
          description = "The 'from' address";
          type = str;
          default = "john@example.com";
        };
        to = mkOption {
          description = "The address that alerts and reports are sent to";
          type = str;
          default = "john@example.com";
        };
        host = mkOption {
          description = "The SMTP server address";
          type = str;
          default = "smtp.example.com";
        };
        user = mkOption {
          description = "The SMTP username";
          type = str;
          default = "john@example.com";
        };
        pwdPath = mkOption {
          description = "Path to the secret containing SMTP password";
          type = path;
        };
      };
    };
  };
}
