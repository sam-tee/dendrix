{
  description = "deploy-py: bootstrap NixOS hosts with nixos-anywhere and sops";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = {nixpkgs, ...}: let
    forAllSystems = f:
      nixpkgs.lib.genAttrs
      ["x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin"]
      (system: f nixpkgs.legacyPackages.${system});
  in {
    packages = forAllSystems (pkgs: rec {
      deploy-py = pkgs.callPackage ./package.nix {};
      default = deploy-py;
    });

    overlays.default = final: _: {deploy-py = final.callPackage ./package.nix {};};


    devShells = forAllSystems (pkgs: {
      default = pkgs.mkShell {
        packages = [(pkgs.python3.withPackages (ps: [ps.ruamel-yaml])) pkgs.ruff pkgs.ty];
      };
    });

    formatter = forAllSystems (pkgs: pkgs.alejandra);
  };
}
