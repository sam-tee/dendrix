_: {
  perSystem = {
    inputs',
    lib,
    pkgs,
    ...
  }: {
    packages =
      lib.genAttrs [
        "cliproxy-usage-ntfy"
        "nixpkgs-pr-tracker"
        "sports-ntfy"
      ] (name: inputs'.${name}.packages.default)
      // lib.genAttrs [
        "deploy-py"
        "nhw"
      ] (name: pkgs.callPackage ./${name}/_package.nix {});
  };
}
