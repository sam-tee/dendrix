{lib, ...}: let
  inherit (lib) mkProfessionalService mkPublicService mkService;
in {
  flake = {
    domains = {
      private = "samtee.party";
      public = "samt.ee";
      professional = "samtee.uk";
    };
    tailnet = "scylla-goblin.ts.net";
    probeUserAgent = "dendrix-probe";
    services = {
      alertmanager = mkService "duet" 9093 "alerts";
      anki = mkService "oracle" 27701 "anki";
      atticd = mkPublicService "oracle" 27702 "cache" // {proxied = false;};
      atuin = mkService "oracle" 8888 "atuin";
      backup = mkService "duet" 0 "";
      bazarr = mkService "u410" 6767 "bazarr";
      caddy = mkService "oracle" 0 "";
      calibre-web = mkPublicService "oracle" 8083 "books";
      cliproxyapi = mkService "u410" 8037 "ai";
      cliproxy-usage-ntfy = mkService "u410" 0 "";
      copyparty = mkService "u410" 3210 "files";
      dns = mkService "oracle" 0 "";
      forgejo = mkProfessionalService "oracle" 3000 "git";
      grafana = mkService "duet" 3030 "grafana";
      home-assistant = mkService "u410" 8123 "ha";
      immich = mkPublicService "u410" 2283 "photos";
      jellyfin = mkPublicService "u410" 8096 "media" // {probePath = "/web/";};
      lidarr = mkService "u410" 8686 "lidarr";
      linkwarden = mkService "u410" 9183 "link";
      loki = mkService "duet" 3100 "logs" // {probePath = "/ready";};
      mealie = mkPublicService "oracle" 9876 "cooking";
      navidrome = mkPublicService "u410" 4533 "music" // {probePath = "/app/";};
      nix-pr = mkService "oracle" 8733 "prs";
      ntfy = mkPublicService "oracle" 4198 "ntfy";
      prometheus = mkService "duet" 9090 "prometheus";
      radarr = mkService "u410" 7878 "radarr";
      searchix = mkService "oracle" 51313 "searchix";
      share = mkPublicService "oracle" 0 "share";
      site = mkService "oracle" 0 "";
      slskd = mkService "u410" 5030 "slskd";
      sonarr = mkService "u410" 8989 "sonarr";
      sports-ntfy = mkPublicService "oracle" 0 "";
      t3 = mkService "oracle" 3773 "t3" // {upstream = "http://127.0.0.1:3773";};
      vaultwarden = mkService "oracle" 8222 "vault";
    };
  };
}
