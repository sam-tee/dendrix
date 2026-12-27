_: {
  perSystem = {
    lib,
    pkgs,
    system,
    ...
  }: {
    packages = lib.optionalAttrs (lib.hasSuffix "-linux" system) {
      agent-screens = pkgs.callPackage ./_package.nix {};
    };
  };
}
