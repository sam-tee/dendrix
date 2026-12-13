{self, ...}: {
  flake.modules.nixos.dns = {
    config,
    lib,
    pkgs,
    ...
  }: let
    dnsconfig = pkgs.writeText "dnsconfig.js" self.dns.dnscontrol;
    creds = pkgs.writeText "creds.json" (builtins.toJSON {
      cloudflare = {
        TYPE = "CLOUDFLAREAPI";
        apitoken = "$CLOUDFLARE_DNS_API_TOKEN";
      };
    });
  in {
    sops.secrets."cloudflareAPI" = {};
    systemd.services.dns-sync = {
      description = "Push DNS records generated from the service registry to Cloudflare";
      after = ["network-online.target"];
      wants = ["network-online.target"];
      wantedBy = ["multi-user.target"];
      restartTriggers = [dnsconfig];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        Restart = "on-failure";
        RestartSec = 60;
        DynamicUser = true;
        EnvironmentFile = config.sops.secrets.cloudflareAPI.path;
        ExecStart = "${lib.getExe pkgs.dnscontrol} push --config ${dnsconfig} --creds ${creds}";
      };
    };
  };
}
