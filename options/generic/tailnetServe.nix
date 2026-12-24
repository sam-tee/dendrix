{
  flake.modules.generic.default = {
    config,
    lib,
    options,
    ...
  }: let
    inherit (lib) attrNames filter getExe mapAttrs' mkIf mkMerge mkOption nameValuePair optionalAttrs platformFromOptions;
    inherit (lib.types) attrsOf port str submodule;
    inherit (platformFromOptions options) isDarwin isLinux;
    cfg = config.tailnetServe;
    serveArgs = entry: "serve --bg --https=${toString entry.port} ${entry.target}";
  in {
    options.tailnetServe = mkOption {
      type = attrsOf (submodule ({config, ...}: {
        options = {
          port = mkOption {
            type = port;
            description = "HTTPS port on the host's tailnet name (`<host>.<tailnet>.ts.net`).";
          };
          target = mkOption {
            type = str;
            default = "http://127.0.0.1:${toString config.port}";
            defaultText = "http://127.0.0.1:<port>";
            description = "URL that `tailscale serve` proxies requests to.";
          };
        };
      }));
      default = {};
      description = ''
        Local services published over HTTPS to the tailnet with
        `tailscale serve`, so devices reach each other directly with
        tailscale-issued certificates.
      '';
    };

    config = mkMerge [
      (optionalAttrs isLinux {
        systemd.services = mkIf (cfg != {}) (
          cfg
          |> mapAttrs' (name: entry: let
            tailscale = getExe config.services.tailscale.package;
          in
            nameValuePair "tailscale-serve-${name}" {
              description = "Serve ${name} over HTTPS on the tailnet";
              # tailscaled rejects concurrent serve config writes (etag mismatch),
              # so each unit waits for the ones sorted before it.
              after =
                ["tailscale-online.target" "tailscaled-autoconnect.service"]
                ++ (attrNames cfg |> filter (other: other < name) |> map (other: "tailscale-serve-${other}.service"));
              wants = ["tailscale-online.target"];
              wantedBy = ["multi-user.target"];
              conflicts = ["shutdown.target"];
              before = ["shutdown.target"];
              unitConfig.DefaultDependencies = false;
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                Restart = "on-failure";
                RestartSec = 10;
                ExecStart = "${tailscale} ${serveArgs entry}";
                ExecStop = "${tailscale} serve --https=${toString entry.port} off";
              };
            })
        );
      })
      (optionalAttrs isDarwin {
        launchd.user.agents = mkIf (cfg != {}) (
          cfg
          |> mapAttrs' (name: entry:
            nameValuePair "tailscale-serve-${name}" {
              command = "/Applications/Tailscale.app/Contents/MacOS/Tailscale ${serveArgs entry}";
              serviceConfig = {
                RunAtLoad = true;
                KeepAlive.SuccessfulExit = false;
                ThrottleInterval = 30;
              };
            })
        );
      })
    ];
  };
}
