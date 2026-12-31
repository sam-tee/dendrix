{self, ...}: {
  flake.modules.nixos.caddy = {
    config,
    lib,
    ...
  }: let
    inherit (lib) attrValues concatStringsSep filterAttrs genAttrs listToAttrs mapAttrs' nameValuePair;
    inherit (self) domains;
    inherit (config.homelab) group user;
    mkCaddyHost = _name: svc:
      nameValuePair svc.fqdn {
        useACMEHost = domains.${svc.zone};
        extraConfig = ''
          encode zstd gzip
          reverse_proxy ${svc.upstream} {
            header_up X-Forwarded-For {client_ip}
            header_up X-Real-IP {client_ip}
          }
        '';
      };
    caddyHosts =
      self.services
      |> filterAttrs (_name: svc: svc.port != 0)
      |> filterAttrs (_name: svc: svc.host != "")
      |> (mapAttrs' mkCaddyHost);
    # Repo links handed out before Forgejo moved to the professional domain
    # keep working; delete together with the legacy DNS record in vars/dns.nix.
    legacyGitHost = with self.services.forgejo; {
      "${subdomain}.${domains.private}" = {
        useACMEHost = domains.private;
        tailnetOnly = false;
        extraConfig = ''
          redir https://${fqdn}{uri} 301
        '';
      };
    };
    # Published at https://www.cloudflare.com/ips/; trusting them makes
    # `client_ip` the visitor behind proxied public services, not the edge.
    cloudflareRanges = [
      "173.245.48.0/20"
      "103.21.244.0/22"
      "103.22.200.0/22"
      "103.31.4.0/22"
      "141.101.64.0/18"
      "108.162.192.0/18"
      "190.93.240.0/20"
      "188.114.96.0/20"
      "197.234.240.0/22"
      "198.41.128.0/17"
      "162.158.0.0/15"
      "104.16.0.0/13"
      "104.24.0.0/14"
      "172.64.0.0/13"
      "131.0.72.0/22"
      "2400:cb00::/32"
      "2606:4700::/32"
      "2803:f800::/32"
      "2405:b500::/32"
      "2405:8100::/32"
      "2a06:98c0::/29"
      "2c0f:f248::/32"
    ];
    catchAllHosts =
      attrValues domains
      |> map (domain:
        nameValuePair "*.${domain}" {
          useACMEHost = domain;
          extraConfig = ''
            respond "Not Found" 404
          '';
        })
      |> listToAttrs;
  in {
    sops.secrets."cloudflareAPI" = {};
    security.acme = {
      acceptTerms = true;
      defaults.email = "sam@${domains.private}";
      certs = genAttrs (attrValues domains) (domain: {
        reloadServices = ["caddy.service"];
        extraDomainNames = ["*.${domain}"];
        dnsProvider = "cloudflare";
        dnsResolver = "1.1.1.1:53";
        group = config.services.caddy.group;
        environmentFile = config.sops.secrets.cloudflareAPI.path;
      });
    };
    services.caddy = {
      enable = true;
      inherit group user;
      globalConfig = ''
        auto_https disable_certs
        servers {
          trusted_proxies static ${concatStringsSep " " cloudflareRanges}
          client_ip_headers CF-Connecting-IP
        }
      '';
      virtualHosts = caddyHosts // legacyGitHost // catchAllHosts;
    };
    networking.firewall.allowedTCPPorts = [80 443];
  };
}
