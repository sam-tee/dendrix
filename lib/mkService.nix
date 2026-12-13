{self, ...}: rec {
  mkGenericService = zone: host: port: subdomain: let
    domain = self.domains.${zone};
  in {
    inherit port host subdomain zone;
    probePath = "/";
    proxied = zone == "public";
    upstream = "http://${host}.${self.tailnet}:${toString port}";
    fqdn =
      if subdomain == ""
      then domain
      else "${subdomain}.${domain}";
  };
  mkService = mkGenericService "private";
  mkPublicService = mkGenericService "public";
  mkProfessionalService = mkGenericService "professional";
}
