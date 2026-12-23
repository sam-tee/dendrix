{self, ...}: let
  inherit (self.cosmetic.theme) attrs defaultVariant;
in {
  flake.modules.nixos = {
    default = self.modules.nixos.unl0kr;
    unl0kr = {
      lib,
      pkgs,
      ...
    }: let
      inherit (lib) concatMapStringsSep concatStringsSep isAttrs isString mapAttrsToList removePrefix replaceStrings toLower;

      variants = ["dark" "light"];
      themeName = variant: "${attrs.name}-${variant}";
      cIdent = variant: replaceStrings ["-"] ["_"] (themeName variant);

      # base04 is too dark for placeholder text on the dark palette (2.4:1), and
      # base00 on base0E is too low in the light one (3.5:1).
      roles = {
        dark = {
          onAccent = "base00";
          placeholder = "base05";
        };
        light = {
          onAccent = "base07";
          placeholder = "base04";
        };
      };

      mkTheme = variant: let
        c = attrs.${variant};
        r = roles.${variant};
        pressed = {
          fg_color = c.${r.onAccent};
          bg_color = c.base0E;
          border_color = c.base0E;
        };
        key = bg: {
          normal = {
            fg_color = c.base05;
            bg_color = bg;
            border_color = c.base04;
          };
          inherit pressed;
        };
        button = {
          border_width = 1;
          corner_radius = 3;
          pad = 8;
          inherit (key c.base03) normal pressed;
        };
      in {
        window.bg_color = c.base00;
        header = {
          bg_color = c.base01;
          border_width = 1;
          border_color = c.base03;
          pad = 20;
          gap = 10;
        };
        keyboard = {
          bg_color = c.base00;
          border_width = 1;
          border_color = c.base03;
          pad = 20;
          gap = 10;
          keys = {
            border_width = 1;
            corner_radius = 3;
            key_char = key c.base02;
            key_non_char = key c.base03;
            key_mod_act = {
              normal = {
                fg_color = c.${r.onAccent};
                bg_color = c.base0D;
                border_color = c.base0D;
              };
              inherit pressed;
            };
            key_mod_inact = key c.base03;
          };
        };
        inherit button;
        textarea = {
          fg_color = c.base05;
          bg_color = c.base01;
          border_width = 1;
          border_color = c.base0E;
          corner_radius = 3;
          pad = 8;
          placeholder_color = c.${r.placeholder};
          cursor = {
            width = 2;
            color = c.base0E;
            period = 700;
          };
        };
        dropdown = {
          inherit button;
          list = {
            fg_color = c.base05;
            bg_color = c.base01;
            selection_fg_color = c.${r.onAccent};
            selection_bg_color = c.base0E;
            border_width = 1;
            border_color = c.base04;
            corner_radius = 0;
            pad = 8;
          };
        };
        label.fg_color = c.base05;
        msgbox = {
          fg_color = c.base05;
          bg_color = c.base01;
          border_width = 1;
          border_color = c.base04;
          corner_radius = 3;
          pad = 20;
          gap = 20;
          dimming = {
            color = c.base00;
            opacity = 225;
          };
        };
        bar = {
          border_width = 1;
          border_color = c.base0E;
          corner_radius = 3;
          indicator.bg_color = c.base0E;
        };
      };

      toC = value:
        if isAttrs value
        then "{ ${concatStringsSep ", " (mapAttrsToList (name: v: ".${name} = ${toC v}") value)} }"
        else if isString value
        then "0x${toLower (removePrefix "#" value)}"
        else toString value;

      themesC = pkgs.writeText "unl0kr-themes.c" ''
        ${concatMapStringsSep "\n" (variant: ''
            static const bbx_theme ${cIdent variant} = {
              .name = "${themeName variant}",
              ${removePrefix "{ " (toC (mkTheme variant))};
          '')
          variants}
        const int bbx_themes_num_themes = ${toString (7 + builtins.length variants)};
      '';
    in {
      boot.initrd.unl0kr = {
        # unl0kr only selects themes compiled into buffybox, so ours are patched into its theme table.
        package = pkgs.buffybox.overrideAttrs (old: {
          # Upstream only implements sticky_shift in buffyboard.
          patches = (old.patches or []) ++ [./_unl0kr-sticky-shift.patch];
          postPatch =
            (old.postPatch or "")
            + ''
              substituteInPlace shared/themes.c \
                --replace-fail 'const int bbx_themes_num_themes = 7;' "$(cat ${themesC})" \
                --replace-fail '&nord_dark' '&nord_dark, ${concatMapStringsSep ", " (v: "&${cIdent v}") variants}'
            '';
        });
        settings = {
          keyboard.sticky_shift = false;
          theme = {
            default = themeName defaultVariant;
            alternate = themeName (
              if defaultVariant == "dark"
              then "light"
              else "dark"
            );
          };
        };
      };
    };
  };
}
