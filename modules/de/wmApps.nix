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
    nixos.wm = installApps "linux";
    darwin.default = installApps "darwin";
  };
}
