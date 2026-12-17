{self, ...}: {
  flake.modules.nixos.calibre-web = {config, ...}: let
    inherit (config.homelab) group machineIP user dataDir;
  in {
    # Temporary workaround, to be removed once the flake.lock nixpkgs
    # includes NixOS/nixpkgs#603382: pytest-check's
    # test_long_locals_follow_verbosity asserts "99" not in the output, but
    # the python3 store path hash on aarch64-linux contains "99".
    nixpkgs.overlays = [
      (_final: prev: {
        pythonPackagesExtensions =
          prev.pythonPackagesExtensions
          ++ [
            (_pyFinal: pyPrev: {
              pytest-check = pyPrev.pytest-check.overridePythonAttrs (old: {
                disabledTests =
                  (old.disabledTests or [])
                  ++ [
                    "test_long_locals_follow_verbosity"
                  ];
              });
            })
          ];
      })
    ];
    services.calibre-web = {
      enable = true;
      inherit group user;
      dataDir = "${dataDir}/calibre-web";
      listen = {
        ip = machineIP;
        inherit (self.services.calibre-web) port;
      };
      options = {
        calibreLibrary = "${dataDir}/books";
        enableBookConversion = true;
        enableBookUploading = true;
      };
    };
    systemd.services.calibre-web.waitForTailscaleIP = true;
  };
}
