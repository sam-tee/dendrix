{
  flake.modules.nixos.default = {
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) mkOption;
    inherit (lib.types) attrsOf submodule;
    inherit ((pkgs.formats.toml {})) type;
  in {
    options.programs.umbriel.settings = mkOption {
      type = submodule {
        freeformType = type;
        options.output = mkOption {
          type = attrsOf (submodule {
            freeformType = type;
            options.workspaces = mkOption {
              inherit type;
              default = "global";
              description = ''
                What the output holds. Outputs listed in {option}`wm.outputs`
                get their workspaces from there; any other output defaults to
                `"global"`, so numbered workspaces are shared across outputs
                rather than umbriel's own per-output `"dynamic"`.
              '';
            };
          });
          default = {};
          description = "Per-output settings, keyed by the connector names `umbriel outputs` prints.";
        };
      };
      default = {};
      description = ''
        Umbriel configuration, written as TOML to {file}`umbriel/config.toml`
        in each hjem user's config directory. See
        <https://docs.noctalia.dev/umbriel/configuration/>.
      '';
    };
  };
}
