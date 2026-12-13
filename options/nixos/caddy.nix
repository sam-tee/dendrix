{self, ...}: {
  flake.modules.nixos.default = {lib, ...}: let
    inherit (lib) hasSuffix mkBefore mkIf mkOption;
    inherit (lib.types) attrsOf bool submodule;
    inherit (self.domains) private;
  in {
    options.services.caddy.virtualHosts = mkOption {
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
        config.extraConfig = mkIf config.tailnetOnly (mkBefore ''
          @outside not remote_ip 100.64.0.0/10 fd7a:115c:a1e0::/48
          abort @outside
        '');
      }));
    };
    # Caddy otherwise runs handle, route, redir and rewrite before abort,
    # which would let those directives answer outside requests first.
    config.services.caddy.globalConfig = ''
      order abort first
    '';
  };
}
