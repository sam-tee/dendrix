{self, ...}: let
  installApps = platform: {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) attrValues filter meta;
  in {
    environment.systemPackages =
      self.wmApps
      |> attrValues
      |> filter (app: app.${platform} != null && app.${platform}.package != null)
      |> map (app: app.${platform}.package {inherit config pkgs;})
      |> filter (package: package != null && meta.availableOn pkgs.stdenv.hostPlatform package);
  };
in {
  flake.modules = {
    nixos.wmApps = {lib, ...}: let
      inherit (lib) attrValues concatMap filter nameValuePair uniqueListToAttrs;
    in {
      imports = [(installApps "linux")];
      xdg.mime.defaultApplications =
        self.wmApps
        |> attrValues
        |> filter (app: app.linux != null)
        |> concatMap (app:
          map (mimeType:
            nameValuePair mimeType (
              if app.linux.desktopId != null
              then app.linux.desktopId
              else throw "wmApps entry for ${app.linux.appId} sets mimeTypes but has no linux.desktopId"
            ))
          app.linux.mimeTypes)
        |> uniqueListToAttrs "wmApps MIME types";
    };
    nixos.wm.imports = [self.modules.nixos.wmApps];
    darwin.default = installApps "darwin";
  };
}
