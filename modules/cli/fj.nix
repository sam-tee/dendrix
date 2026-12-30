{self, ...}: {
  flake.modules.generic = {
    default = self.modules.generic.fj;
    fj = {
      config,
      username,
      pkgs,
      ...
    }: let
      homeDir = config.xdg.dirs.homeDir;
      forgejoFqdn = self.services.forgejo.fqdn;
      keysPath =
        if pkgs.stdenv.hostPlatform.isDarwin
        then "${homeDir}/Library/Application Support/forgejo-cli.forgejo-cli/keys.json"
        else "${config.xdg.dirs.dataDir}/forgejo-cli/keys.json";
    in {
      environment = {
        systemPackages = [pkgs.forgejo-cli];
        variables.FJ_FALLBACK_HOST = "https://${forgejoFqdn}";
      };
      sops.secrets."fj-token".owner = username;
      sops.templates."fj-keys.json" = {
        owner = username;
        mode = "0600";
        path = keysPath;
        content = ''
          {"hosts":{"${forgejoFqdn}":{"type":"Application","token":"${config.sops.placeholder."fj-token"}"}},"aliases":{},"default_ssh":["${forgejoFqdn}"]}
        '';
      };
    };
  };
}
