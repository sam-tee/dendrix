{lib, ...}: let
  inherit (lib) mkOption;
  inherit (lib.types) bool str submodule enum attrsOf listOf nullOr int;
in {
  options.flake.hosts = mkOption {
    type = attrsOf (submodule ({config, ...}: {
      options = {
        username = mkOption {
          type = str;
          default = "";
        };
        system = mkOption {
          type = str;
          default = "";
        };
        pubKey = mkOption {
          type = str;
          default = "";
        };
        remoteBuilder = mkOption {
          type = submodule {
            options = {
              publicHostKey = mkOption {
                type = nullOr str;
                default = null;
                description = "Base64 SSH host key for nix remote builder. Set to opt this host in as a builder.";
              };
              maxJobs = mkOption {
                type = int;
                default = 4;
                description = "maxJobs for this host when used as a nix remote builder.";
              };
              speedFactor = mkOption {
                type = int;
                default = 1;
                description = "speedFactor for this host when used as a nix remote builder.";
              };
            };
          };
          default = {};
          description = "Nix remote builder config. Hosts with remoteBuilder.publicHostKey set become buildMachines.";
        };
        forgejoRunner.uuid = mkOption {
          type = nullOr str;
          default = null;
          description = "UUID of this host's registered Forgejo Actions runner. Set it on a server host to run a native runner, labelled `native`, `nix` and the host's `system` (e.g. `aarch64-linux`), whose token is read from the `forgejo/runners/<hostname>` secret.";
        };
        syncID = mkOption {
          type = str;
          default = "";
          description = "Syncthing device ID. Hosts with one join the shared folders and get their certificate from the `syncthing/<hostname>/{cert,key}` secrets, so the ID survives reinstalls.";
        };
        syncCertVendored = mkOption {
          type = bool;
          default = true;
          description = "Whether this host's Syncthing certificate is in the `syncthing/<hostname>/{cert,key}` secrets. Set false to let Syncthing keep the certificate it generated, until the pair is added to secrets.yaml.";
        };
        hostType = mkOption {
          type = enum ["server" "desktop" "darwin" "mobile" "iso" "other"];
          default = "other";
        };
        tailscaleIP = mkOption {
          type = str;
          default = "0.0.0.0";
          description = "Tailscale IP of the host - used to bind services to. The default binds services on all interfaces, for hosts without a fixed Tailscale IP.";
        };
        publicIP = mkOption {
          type = nullOr str;
          default = null;
          description = "Public IPv4 address of a host reachable from the internet. Public DNS records for services behind this host's Caddy point here.";
        };
        modules = mkOption {
          type = listOf str;
          default = [];
          description = "Extra flake modules to import for this host, resolved in the mk* helper's namespace (e.g. self.modules.nixos). Desktop/server hosts also auto-import `<hostname>Hardware` (required) and `<hostname>Disko` when defined. Adding `deploy` to a desktop/server host builds only the minimal `deploy` bundle (plus boot, hardware and disko) and ignores every other module, for a first install with deploy-py.";
        };
        autoDeploy = mkOption {
          type = bool;
          default = config.hostType == "server";
          defaultText = ''hostType == "server"'';
          description = "Run comin so this host deploys itself from the `deploy` branch, which CI advances after a successful build on main (see modules/system/comin.nix).";
        };
      };
    }));
  };
}
