{self, ...}: let
  inherit (self.services) loki;
in {
  flake.modules.nixos = {
    loki = {config, ...}: let
      inherit (config.services.loki) dataDir;
    in {
      services.loki = {
        enable = true;
        configuration = {
          auth_enabled = false;
          analytics.reporting_enabled = false;
          server = {
            http_listen_address = config.homelab.machineIP;
            http_listen_port = loki.port;
            grpc_listen_address = "127.0.0.1";
            log_level = "warn";
          };
          # Otherwise the frontend advertises the LAN address, where the
          # localhost-only gRPC listener never answers and queries hang.
          frontend.address = "127.0.0.1";
          common = {
            path_prefix = dataDir;
            replication_factor = 1;
            ring = {
              instance_addr = "127.0.0.1";
              kvstore.store = "inmemory";
            };
            storage.filesystem = {
              chunks_directory = "${dataDir}/chunks";
              rules_directory = "${dataDir}/rules";
            };
          };
          schema_config.configs = [
            {
              from = "2026-12-01";
              store = "tsdb";
              object_store = "filesystem";
              schema = "v13";
              index = {
                prefix = "index_";
                period = "24h";
              };
            }
          ];
          limits_config = {
            retention_period = "30d";
            # The default of 500 is far below a week of distinct visitor IPs
            # (~11,000 in a sample week), which the Sites dashboard ranks.
            max_query_series = 50000;
          };
          compactor = {
            working_directory = "${dataDir}/compactor";
            retention_enabled = true;
            delete_request_store = "filesystem";
          };
        };
      };
      systemd.services.loki.waitForTailscaleIP = true;
    };

    caddy = {
      config,
      hostname,
      lib,
      pkgs,
      ...
    }: {
      services.alloy.enable = true;
      environment.etc."alloy/caddy.alloy".text = ''
        local.file_match "caddy" {
          path_targets = [{
            __path__ = "${config.services.caddy.accessLog}",
            job      = "caddy",
            host     = "${hostname}",
          }]
        }

        loki.source.file "caddy" {
          targets    = local.file_match.caddy.targets
          forward_to = [loki.process.caddy.receiver]
        }

        loki.process "caddy" {
          stage.json {
            expressions = { ts = "ts", site = "site", client_ip = "request.client_ip" }
          }
          stage.geoip {
            db      = "${pkgs.dbip-country-lite}/share/dbip/dbip-country-lite.mmdb"
            db_type = "country"
            source  = "client_ip"
          }
          stage.geoip {
            db      = "${pkgs.dbip-asn-lite}/share/dbip/dbip-asn-lite.mmdb"
            db_type = "asn"
            source  = "client_ip"
          }
          // Metadata rather than labels: a stream per country, network or visitor
          // would multiply Loki's streams for little query speed-up.
          stage.structured_metadata {
            values = { country = "geoip_country_code", network = "geoip_autonomous_system_organization", client_ip = "" }
          }
          stage.timestamp {
            source = "ts"
            format = "Unix"
          }
          stage.labels {
            values = { site = "" }
          }
          stage.label_drop {
            values = ["filename"]
          }
          forward_to = [loki.write.default.receiver]
        }

        loki.write "default" {
          endpoint {
            url = "http://${lib.mkTsIp loki.host}:${toString loki.port}/loki/api/v1/push"
          }
        }
      '';
      systemd.services.alloy.serviceConfig.SupplementaryGroups = [config.services.caddy.group];
    };
  };
}
