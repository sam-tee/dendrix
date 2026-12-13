{self, ...}: {
  flake.modules.nixos.caddy = {
    config,
    lib,
    ...
  }: let
    inherit (lib) attrValues filterAttrs genAttrs listToAttrs mapAttrs' nameValuePair;
    inherit (self) domains;
    inherit (config.homelab) group user;
    mkCaddyHost = _name: svc:
      nameValuePair svc.fqdn {
        useACMEHost = domains.${svc.zone};
        extraConfig = ''
          encode zstd gzip
          reverse_proxy ${svc.upstream}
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
      '';
      virtualHosts = caddyHosts // legacyGitHost // catchAllHosts;
    };
    networking.firewall.allowedTCPPorts = [80 443];
  };
}
