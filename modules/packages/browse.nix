_: {
  perSystem = {
    pkgs,
    lib,
    system,
    ...
  }: let
    inherit (lib) optionalAttrs;
    inherit (lib.licenses) mit;
    inherit (lib.sourceTypes) binaryNativeCode;
    sources = {
      # The musl builds are static, so they need no patchelf on NixOS
      x86_64-linux = {
        platform = "linux-x64-musl";
        hash = "sha512-L+SWZ6EjRa5/WV8E3X7jCWajWm6RZcDmf9eQdKxmYjzvxFgwR7rMPq2AItYV9lGdcBLUigjfEZsx4dfoEpVG9Q==";
      };
      aarch64-linux = {
        platform = "linux-arm64-musl";
        hash = "sha512-omMVCzIg/Xxawvpi86KAcegI57UcxSaFfL58HDvMrmeOeq5RL6cq2QRIMsUSy7ProfnaJCgraltsbm3IRMsbnQ==";
      };
      aarch64-darwin = {
        platform = "darwin-arm64";
        hash = "sha512-c3jdW5KyvTkfLPThVxowNaHydLd8asiUvb85sSvfSrLRaBpECFrpNO+OICUZnebsHc/hDX9rXZ2DahkYN5+dKA==";
      };
    };
  in
    optionalAttrs (sources ? ${system}) {
      packages.browse = pkgs.stdenvNoCC.mkDerivation (finalAttrs: let
        inherit (sources.${system}) platform hash;
      in {
        pname = "browse";
        version = "0.1.5";

        src = pkgs.fetchurl {
          url = "https://registry.npmjs.org/@opencode/browse-${platform}/-/browse-${platform}-${finalAttrs.version}.tgz";
          inherit hash;
        };

        dontConfigure = true;
        dontBuild = true;

        installPhase = ''
          runHook preInstall
          install -Dm755 bin/browse $out/bin/browse
          runHook postInstall
        '';

        meta = {
          description = "MCP server and relay that let agents drive your real Chromium browser through the browse extension";
          homepage = "https://github.com/anomalyco/browse";
          license = mit;
          mainProgram = "browse";
          platforms = builtins.attrNames sources;
          sourceProvenance = [binaryNativeCode];
        };
      });
    };
}
