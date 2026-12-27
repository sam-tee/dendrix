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
      # The only darwin runner is on the GitHub mirror, which builds after a
      # merge. Evaluating these on hp catches errors in pull requests;
      # nix-fast-build skips building them because their system differs.
      // lib.optionalAttrs (system == "x86_64-linux") {
        darwin = self.packages.aarch64-darwin;
      })
    self.checks;
}
