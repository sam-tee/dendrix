{
  lib,
  self,
  ...
}: {
  # One attrset per system, so each native runner evaluates and builds only
  # its own system in a single nix-eval-jobs pass.
  flake.ciJobs =
    builtins.mapAttrs (system: checks:
      {
        inherit checks;
        packages = self.packages.${system};
        devShells = self.devShells.${system};
      }
      # There is no darwin runner; nix-fast-build evaluates these on hp but
      # skips building them because their system differs.
      // lib.optionalAttrs (system == "x86_64-linux") {
        darwin = self.packages.aarch64-darwin;
      })
    self.checks;
}
