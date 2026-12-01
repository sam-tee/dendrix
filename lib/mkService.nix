{self, ...}: rec {
  mkGenericService = isPublic: host: port: subdomain: {
    inherit port host subdomain;
    probePath = "/";
    tailnetOnly = !isPublic;
    fqdn =
      if subdomain == ""
      then self.domain
      else "${subdomain}.${self.domain}";
  };
  mkService = mkGenericService false;
  mkPublicService = mkGenericService true;
}
