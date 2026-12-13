{
  inputs,
  self,
  ...
}: {
  imports = [inputs.flake-parts.flakeModules.modules];
  systems = [
    "x86_64-linux"
    "aarch64-linux"
    "aarch64-darwin"
  ];
  perSystem = {
    system,
    pkgs,
    ...
  }: {
    _module.args.pkgs = import inputs.nixpkgs {
      inherit system;
      config = {
        allowUnfree = true;
        allowUnsupportedSystem = false;
        allowAliases = false;
      };
    };
    devShells.default = pkgs.mkShell {
      packages = with pkgs; [
        age
        ssh-to-age
        sops
      ];
    };
    formatter = pkgs.alejandra;
    checks = {
      alejandra =
        pkgs.runCommand "alejandra-check" {
          src = self;
          nativeBuildInputs = [pkgs.alejandra];
        } ''
          alejandra --check "$src"
          touch $out
        '';
      statix =
        pkgs.runCommand "statix-check" {
          src = self;
          nativeBuildInputs = [pkgs.statix];
        } ''
          statix check "$src"
          touch $out
        '';
      dns =
        pkgs.runCommand "dns-check" {
          nativeBuildInputs = [pkgs.dnscontrol];
        } ''
          HOME=$TMPDIR dnscontrol check --config ${pkgs.writeText "dnsconfig.js" self.dns.dnscontrol}
          touch $out
        '';
      deadnix =
        pkgs.runCommand "deadnix-check" {
          src = self;
          nativeBuildInputs = [pkgs.deadnix];
        } ''
          deadnix --fail "$src"
          touch $out
        '';
    };
  };
}
