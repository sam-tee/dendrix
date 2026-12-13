{
  flake.modules.generic.default = {
    config,
    lib,
    options,
    pkgs,
    ...
  }: let
    inherit (lib) boolToString concatStrings escapeShellArg escapeXML isBool isInt literalExpression mapAttrsToList mkEnableOption mkIf mkOption platformFromOptions;
    inherit (lib.types) attrsOf bool int oneOf package str;

    cfg = config.programs.libreoffice;
    inherit (platformFromOptions options) isDarwin;

    toXcuItem = path: name: value: let
      type =
        if isBool value
        then "boolean"
        else if isInt value
        then "int"
        else "string";
      text =
        if isBool value
        then boolToString value
        else toString value;
    in ''
      <item oor:path="${escapeXML path}"><prop oor:name="${escapeXML name}" oor:op="fuse" oor:type="xs:${type}"><value>${escapeXML text}</value></prop></item>
    '';

    layer = pkgs.writeTextDir "data/nix-settings.xcu" ''
      <?xml version="1.0" encoding="UTF-8"?>
      <oor:items xmlns:oor="http://openoffice.org/2001/registry" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
      ${concatStrings (mapAttrsToList (path: props: concatStrings (mapAttrsToList (toXcuItem path) props)) cfg.settings)}</oor:items>
    '';

    # The app bundle's `registry` dir is an `xcsxcu` layer, whose `data/*.xcu`
    # files are read one level above its `.xcd` files, so the set members
    # they modify already exist.
    darwinPackage = cfg.package.overrideAttrs (old: {
      postInstall =
        (old.postInstall or "")
        + ''
          install -Dm444 ${layer}/data/nix-settings.xcu \
            "$out/Applications/LibreOffice.app/Contents/Resources/registry/data/nix-settings.xcu"
        '';
    });

    # The Linux wrapper execs the unwrapped soffice, whose registry can't be
    # extended without rebuilding LibreOffice, so the layer is inserted into
    # its CONFIGURATION_LAYERS instead, below extensions and the user layer.
    linuxLayers = pkgs.runCommand "libreoffice-configuration-layers" {} ''
      layers=$(sed -n 's/^CONFIGURATION_LAYERS=//p' ${cfg.package.unwrapped}/lib/libreoffice/program/fundamentalrc)
      if [[ $layers != *" bundledext:"* ]]; then
        echo "unexpected CONFIGURATION_LAYERS in fundamentalrc: $layers" >&2
        exit 1
      fi
      printf '%s' "''${layers/ bundledext:/ xcsxcu:file://${layer} bundledext:}" > $out
    '';
    linuxPackage = cfg.package.override (old: {
      extraMakeWrapperArgs =
        (old.extraMakeWrapperArgs or [])
        ++ [
          "--run"
          (escapeShellArg ''export CONFIGURATION_LAYERS="$(<${linuxLayers})"'')
        ];
    });
  in {
    options.programs.libreoffice = {
      enable = mkEnableOption "LibreOffice";

      package = mkOption {
        type = package;
        default =
          if isDarwin
          then pkgs.libreoffice-bin
          else pkgs.libreoffice;
        defaultText = literalExpression "if isDarwin then pkgs.libreoffice-bin else pkgs.libreoffice";
        description = ''
          LibreOffice package to install. On Linux it must be built with
          nixpkgs' LibreOffice wrapper, which provides `override` with
          `extraMakeWrapperArgs`.
        '';
      };

      settings = mkOption {
        type = attrsOf (attrsOf (oneOf [bool int str]));
        default = {};
        example = {
          "/org.openoffice.Office.Common/Misc".SymbolStyle = "colibre";
          "/org.openoffice.Office.Common/Save/Document".WarnAlienFormat = false;
        };
        description = ''
          Configuration defaults, keyed by `oor:path` and then property name,
          as LibreOffice writes them to `registrymodifications.xcu`. They are
          installed as a registry layer below the user profile, so changes
          made in the app still take precedence.
        '';
      };
    };

    config = mkIf cfg.enable {
      environment.systemPackages = [
        (
          if cfg.settings == {}
          then cfg.package
          else if isDarwin
          then darwinPackage
          else linuxPackage
        )
      ];
    };
  };
}
