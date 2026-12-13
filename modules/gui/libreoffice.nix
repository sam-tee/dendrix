{self, ...}: {
  flake.modules = {
    darwin.default = self.modules.generic.libreoffice;
    nixos.linuxAll = self.modules.generic.libreoffice;
    generic.libreoffice = {
      lib,
      options,
      pkgs,
      ...
    }: let
      inherit (lib) genAttrs genAttrs' mergeAttrsList mkIf nameValuePair platformFromOptions;
      inherit (platformFromOptions options) isLinux;
      modules = ["Writer" "Calc" "Impress" "Draw"];
      ribbon = "notebookbar.ui";
      factory = service: "/org.openoffice.Setup/Office/Factories/org.openoffice.Setup:Factory['com.sun.star.${service}']";
      officeFont = "Carlito";
      fontFallbacks = "${officeFont};Calibri;Liberation Sans;Albany AMT;Albany;Arial;Arimo;Nimbus Sans L;DejaVu Sans;Helvetica;Lucida;Geneva;Helmet;Arial Unicode MS;Lucida Sans Unicode;Tahoma;SansSerif";
    in {
      # The darwin app bundles Carlito, but the Linux build doesn't.
      fonts.packages = mkIf isLinux [pkgs.carlito];

      programs.libreoffice = {
        enable = true;
        settings = mergeAttrsList [
          {
            "/org.openoffice.Office.UI.ToolbarMode" = genAttrs' modules (module: nameValuePair "Active${module}" ribbon);
            "/org.openoffice.Office.Common/Misc".SymbolStyle = "colibre";
            "/org.openoffice.Office.Common/Save/Document".WarnAlienFormat = false;
            ${factory "text.TextDocument"}.ooSetupFactoryDefaultFilter = "MS Word 2007 XML";
            ${factory "sheet.SpreadsheetDocument"}.ooSetupFactoryDefaultFilter = "Calc MS Excel 2007 XML";
            ${factory "presentation.PresentationDocument"}.ooSetupFactoryDefaultFilter = "Impress MS PowerPoint 2007 XML";
            "/org.openoffice.Office.Calc/Formula/Syntax".Grammar = 1;
            "/org.openoffice.Office.Writer/DefaultFont" =
              genAttrs ["Standard" "Heading" "List" "Caption" "Index"] (_: officeFont)
              # 11pt, in 1/100 mm
              // {StandardHeight = 388;};
            "/org.openoffice.VCL/DefaultFonts/org.openoffice.VCL:LocalizedDefaultFonts['en']" = {
              LATIN_SPREADSHEET = fontFallbacks;
              LATIN_PRESENTATION = fontFallbacks;
            };
          }
          (genAttrs' modules (module:
            nameValuePair
            "/org.openoffice.Office.UI.ToolbarMode/Applications/org.openoffice.Office.UI.ToolbarMode:Application['${module}']"
            {Active = ribbon;}))
        ];
      };
    };
  };
}
