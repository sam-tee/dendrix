{self, ...}: let
  mkT3code = pkgs: channel: appName:
    pkgs.callPackage ./_package.nix {
      t3code-unwrapped = pkgs.callPackage ./_unwrapped.nix {
        sources = builtins.fromJSON (builtins.readFile ./sources-${channel}.json);
        inherit appName;
      };
    };
  channels = pkgs: {
    t3code-stable = mkT3code pkgs "stable" "T3 Code (Beta)";
    t3code-unstable = mkT3code pkgs "unstable" "T3 Code (Nightly)";
  };
in {
  flake = {
    # nixpkgs' from-source t3code is ad-hoc signed on darwin, and the Keychain
    # pins ad-hoc apps by hash, so each rebuild can ask to re-approve access
    # to T3's secrets; the official builds have a stable Developer ID instead.
    overlays.t3code = final: _prev: channels final;
    modules.generic.default.nixpkgs.overlays = [self.overlays.t3code];
  };

  perSystem = {pkgs, ...}: {
    packages = channels pkgs;
  };
}
