{self, ...}: {
  flake.modules.nixos.server = {
    config,
    hostname,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) mkIf mkMerge;
    inherit (self.hosts.${hostname}) forgejoRunner system;
    secret = "forgejo/runners/${hostname}";
  in
    mkIf (forgejoRunner.uuid != null) (mkMerge [
      {
        sops.secrets.${secret}.restartUnits = ["forgejo-runner-default.service"];
        systemd.services.forgejo-runner-default = {
          after = ["tailscale-online.target"];
          wants = ["tailscale-online.target"];
        };
        services.forgejo-runner = {
          package = pkgs.forgejo-runner;
          instances.default = {
            enable = true;
            settings.server.connections.default = {
              # Over the tailnet rather than ROOT_URL, so CI can still release a fix
              # when the public name, its cert or Caddy is broken.
              url = self.services.forgejo.upstream;
              inherit (forgejoRunner) uuid;
            };
            secrets.server.connections.default.token_url = config.sops.secrets.${secret}.path;
            hostPackages = with pkgs; [
              attic-client
              bash
              coreutils
              curl
              gawk
              git
              jq
              nix
              nodejs
              openssh
            ];
            settings.runner.labels = [
              "native:host"
              "nix:host"
              "${system}:host"
            ];
          };
        };
      }
      (mkIf (self.services.forgejo.host == hostname) {
        systemd.services.forgejo-runner-default = {
          after = ["forgejo.service"];
          wants = ["forgejo.service"];
        };
      })
    ]);
}
