{self, ...}: {
  flake.modules.nixos.default = {
    config,
    lib,
    ...
  }: let
    inherit (lib) hasSuffix mkBefore mkDefault mkIf mkMerge mkOption;
    inherit (lib.types) attrsOf bool path submodule;
    inherit (self.domains) private;
    caddy = config.services.caddy;
  in {
    options.services.caddy = {
      accessLog = mkOption {
        type = path;
        default = "${caddy.logDir}/access.log";
        defaultText = "\${config.services.caddy.logDir}/access.log";
        readOnly = true;
        description = ''
          JSON access log every virtual host writes to, one line per request
          tagged with the vhost's name in `site`. Uptime probes are left out.
        '';
      };
      virtualHosts = mkOption {
        type = attrsOf (submodule ({
          config,
          name,
          ...
        }: {
          options.tailnetOnly = mkOption {
            type = bool;
            default = name == private || hasSuffix ".${private}" name;
            defaultText = "whether the host name is under `domains.private`";
            description = ''
              Abort requests that don't come from a tailnet address. On by
              default for every host under the private domain, so a vhost
              there is gated unless it explicitly opts out.
            '';
          };
          config = {
            # One shared file rather than nixpkgs' file per host, so the
            # shipper follows a single path and never picks up rotated copies.
            logFormat = mkDefault ''
              output file ${caddy.accessLog} {
                mode 0640
              }
              format filter {
                request>headers>Authorization delete
                request>headers>Proxy-Authorization delete
                request>headers>Cookie delete
                request>headers>X-Api-Key delete
                request>headers>X-Emby-Authorization delete
                request>headers>X-Emby-Token delete
                request>headers>X-Mediabrowser-Token delete
                resp_headers>Set-Cookie delete
                request>uri query {
                  delete access_token
                  delete api_key
                  delete ApiKey
                  delete auth
                  delete token
                }
                wrap json
              }
            '';
            extraConfig = mkMerge [
              (mkIf config.tailnetOnly (mkBefore ''
                @outside not remote_ip 100.64.0.0/10 fd7a:115c:a1e0::/48
                abort @outside
              ''))
              ''
                log_append <site "${name}"
                @uptimeProbe header User-Agent "${self.probeUserAgent}"
                log_skip @uptimeProbe
              ''
            ];
          };
        }));
      };
    };
    # Caddy otherwise runs handle, route, redir and rewrite before abort,
    # which would let those directives answer outside requests first. The
    # site tag goes ahead of abort, set early, or blocked requests are
    # logged without it.
    config.services.caddy.globalConfig = ''
      order abort first
      order log_append before abort
    '';
  };
}
