{
  lib,
  self,
  ...
}: let
  inherit (lib) attrValues filterAttrs;
  inherit (self) domains services;
  edge = self.hosts.${services.caddy.host};
  mkRecord = type: name: target: {
    inherit type name target;
    proxied = false;
  };
  exposed =
    services
    |> filterAttrs (_: svc: svc.zone != "private" && svc.subdomain != "" && svc.host != "")
    |> attrValues;
  mkServiceRecord = svc: mkRecord "A" svc.subdomain edge.publicIP // {inherit (svc) proxied;};
  recordsFor = zone: exposed |> builtins.filter (svc: svc.zone == zone) |> map mkServiceRecord;
  records = {
    ${domains.private} =
      [
        (mkRecord "A" "@" edge.tailscaleIP)
        (mkRecord "A" "*" edge.tailscaleIP)
        (mkRecord "CNAME" "brevo1._domainkey" "b1.samtee-party.dkim.brevo.com.")
        (mkRecord "CNAME" "brevo2._domainkey" "b2.samtee-party.dkim.brevo.com.")
        (mkRecord "TXT" "_dmarc" "v=DMARC1; p=none; rua=mailto:rua@dmarc.brevo.com")
        (mkRecord "TXT" "@" "brevo-code:0ba24207326e771dc286348ad3e794b1")
      ]
      # Old repo links redirect to the new Forgejo host; drop together with
      # the legacy Caddy host.
      ++ [(mkRecord "A" services.forgejo.subdomain edge.publicIP)];
    ${domains.public} = [(mkRecord "A" "@" edge.publicIP)] ++ recordsFor "public";
    ${domains.professional} =
      [
        (mkRecord "ALIAS" "@" "samtee.pages.dev." // {proxied = true;})
        (mkRecord "CNAME" "www" "samtee.uk." // {proxied = true;})
      ]
      ++ recordsFor "professional";
  };
in {
  flake.dns = {
    inherit records;
    # The zones are fully owned, so without the IGNOREs a push would delete
    # the TXT records lego creates while a DNS-01 certificate order is live.
    dnscontrol = ''
      var records = ${builtins.toJSON records};
      var cloudflare = NewDnsProvider("cloudflare", "CLOUDFLAREAPI");
      var none = NewRegistrar("none", "NONE");

      function toRecord(r) {
        var proxy = r.proxied ? CF_PROXY_ON : CF_PROXY_OFF;
        if (r.type === "A") return A(r.name, r.target, proxy);
        if (r.type === "ALIAS") return ALIAS(r.name, r.target, proxy);
        if (r.type === "CNAME") return CNAME(r.name, r.target, proxy);
        if (r.type === "TXT") return TXT(r.name, r.target);
        throw "unsupported record type " + r.type;
      }

      for (var domain in records) {
        D(
          domain,
          none,
          DnsProvider(cloudflare),
          DefaultTTL(1),
          IGNORE("_acme-challenge", "TXT"),
          IGNORE("_acme-challenge.**", "TXT"),
          records[domain].map(toRecord)
        );
      }
    '';
  };
}
