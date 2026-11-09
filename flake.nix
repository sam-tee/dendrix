{
  description = "nhw: deploy NixOS and nix-darwin hosts from a flake via nh";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = {nixpkgs, ...}: let
    forAllSystems = f:
      nixpkgs.lib.genAttrs
      ["x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin"]
      (system: f nixpkgs.legacyPackages.${system});
  in {
    packages = forAllSystems (pkgs: rec {
      nhw = pkgs.callPackage ./package.nix {};
      default = nhw;
    });

    overlays.default = final: _: {nhw = final.callPackage ./package.nix {};};


    devShells = forAllSystems (pkgs: {
      default = pkgs.mkShell {
        packages = [pkgs.python3 pkgs.ruff pkgs.ty];
      };
    });

    formatter = forAllSystems (pkgs: pkgs.alejandra);
  };
}
