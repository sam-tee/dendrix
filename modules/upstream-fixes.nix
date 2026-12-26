# Temporary build fixes for nixpkgs-unstable regressions, each tracked on
# the nixpkgs PR tracker. Drop an override once flake.lock's nixpkgs
# includes its PR; each one is written to become a no-op by then so the
# nightly lock update keeps building.
{
  lib,
  self,
  ...
}: {
  flake = {
    overlays.upstream-fixes = final: prev: {
      # NixOS/nixpkgs#606829: nixd fails to compile against the default LLVM.
      # Upstream renames the argument to llvmPackages_21, which disables this.
      nixd =
        if lib.functionArgs prev.nixd.override ? llvmPackages
        then prev.nixd.override {llvmPackages = final.llvmPackages_21;}
        else prev.nixd;

      # NixOS/nixpkgs#607213: the Python project is named proton-vpn-gtk-app.
      proton-vpn =
        if prev.stdenv.hostPlatform.isLinux
        then prev.proton-vpn.overridePythonAttrs {dontCheckPythonMetadata = true;}
        else prev.proton-vpn;

      # NixOS/nixpkgs#607184: orjson is now a wrapper around meteorjson, which
      # uv cannot find offline unless its wheel is in UV_FIND_LINKS.
      anki = prev.anki.overridePythonAttrs (old: {
        env =
          old.env
          // {
            UV_FIND_LINKS = final.runCommand "uv-wheels-meteorjson" {} ''
              mkdir -p $out
              ln -s ${old.env.UV_FIND_LINKS}/* $out
              ln -sf ${final.python3.pkgs.meteorjson.dist}/*.whl $out
            '';
          };
      });

      # NixOS/nixpkgs#605945 (0.6.28 allows SQLAlchemy <2.2) and
      # NixOS/nixpkgs#607291 (the Python project is named calibreweb).
      calibre-web = prev.calibre-web.overridePythonAttrs (old: {
        pythonRelaxDeps = (old.pythonRelaxDeps or []) ++ ["sqlalchemy"];
        dontCheckPythonMetadata = true;
      });

      pythonPackagesExtensions =
        prev.pythonPackagesExtensions
        ++ [
          (pyFinal: pyPrev: {
            # nixpkgs turned `magic` into an alias of file-magic, so it is
            # missing with allowAliases = false, but copyparty's package
            # still asks for it.
            magic = pyPrev.magic or pyFinal.file-magic;

            # NixOS/nixpkgs#607175: flit_core 4 rejects `author` and the <4 pin.
            flask-principal = pyPrev.flask-principal.overridePythonAttrs (old: {
              postPatch =
                (old.postPatch or "")
                + ''
                  substituteInPlace pyproject.toml \
                    --replace-quiet 'author = [{ name = "Ali Afshar" }]' 'authors = [{ name = "Ali Afshar" }]' \
                    --replace-quiet 'requires = ["flit_core<4"]' 'requires = ["flit_core"]'
                '';
            });

            # NixOS/nixpkgs#607230: pins flit_core <4.
            flask-dance = pyPrev.flask-dance.overridePythonAttrs (old: {
              postPatch =
                (old.postPatch or "")
                + ''
                  substituteInPlace pyproject.toml \
                    --replace-quiet 'flit_core >=3.2,<4' 'flit_core'
                '';
            });

            # NixOS/nixpkgs#607216: pins importlib-metadata <=9.
            comicapi = pyPrev.comicapi.overridePythonAttrs (old: {
              pythonRelaxDeps = (old.pythonRelaxDeps or []) ++ ["importlib-metadata"];
            });
          })
        ];
    };
    modules.generic.default.nixpkgs.overlays = [self.overlays.upstream-fixes];
  };
}
