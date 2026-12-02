_: {
  perSystem = {
    pkgs,
    lib,
    system,
    ...
  }:
    lib.optionalAttrs (system == "x86_64-linux" || system == "aarch64-linux") (let
      version = "0.1.14-nightly.20261201.5580";
      desktop_asset_x86_64 = "T3-Code-Nightly-x86_64.AppImage";
      desktop_asset_aarch64 = "T3-Code-Nightly-arm64.AppImage";
      desktop_hash_x86_64 = "sha256-uWTR8uHyScRSIKc75s0hk5i01fWhDeE9wCx/l+kdJNQ=";
      desktop_hash_aarch64 = "sha256-nYvOq8kVOF06euik+JgFg/Iz2uEdB3xjXk7WwkzGn6M=";
      cli_hash_x86_64 = "sha256-Mawnouz7lVUZjfyISidGDlPu4JhjdDoJseGf5CmpVo8=";
      cli_hash_aarch64 = "sha256-q+xA28nlBObM4yuOwp5KaOcEB8dq+FbrLUcGKXXPfc8=";
      isX86 = system == "x86_64-linux";
      desktopSrc = pkgs.fetchurl (
        if isX86
        then {
          url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/${desktop_asset_x86_64}";
          hash = desktop_hash_x86_64;
        }
        else {
          url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/${desktop_asset_aarch64}";
          hash = desktop_hash_aarch64;
        }
      );
      appimageContents = pkgs.appimageTools.extract {
        pname = "t3code-desktop";
        inherit version;
        src = desktopSrc;
      };
    in {
      packages.t3code-nightly = pkgs.stdenv.mkDerivation {
        pname = "t3";
        inherit version;
        src = pkgs.fetchurl (
          if isX86
          then {
            url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/t3-${version}-linux-x64.tar.gz";
            hash = cli_hash_x86_64;
          }
          else {
            url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/t3-${version}-linux-arm64.tar.gz";
            hash = cli_hash_aarch64;
          }
        );
        sourceRoot =
          if isX86
          then "t3-${version}-linux-x64"
          else "t3-${version}-linux-arm64";
        nativeBuildInputs = with pkgs; [autoPatchelfHook];
        # vulkan-loader: @transcribe-cpp ships a Vulkan ggml backend
        # (libggml-vulkan.so); drivers are found at runtime via /run/opengl-driver.
        buildInputs = with pkgs; [stdenv.cc.cc.lib vulkan-loader];
        # node_modules ships musl prebuilds next to the glibc ones; they are
        # never loaded on NixOS, so their libc dependency can stay unresolved.
        autoPatchelfIgnoreMissingDeps = ["libc.musl-*.so.1"];
        dontStrip = true;
        installPhase = ''
          runHook preInstall
          mkdir -p $out/share/t3 $out/bin
          cp -r . $out/share/t3/
          ln -s $out/share/t3/t3 $out/bin/t3
          runHook postInstall
        '';
        meta = {
          description = "T3 Code server (nightly tarball repackaged)";
          platforms = ["x86_64-linux" "aarch64-linux"];
          mainProgram = "t3";
        };
      };

      packages.t3code-desktop-nightly = pkgs.appimageTools.wrapType2 {
        pname = "t3code-desktop";
        inherit version;
        src = desktopSrc;
        extraInstallCommands = ''
          install -m 444 -D ${appimageContents}/t3code.desktop $out/share/applications/t3code.desktop
          cp -r ${appimageContents}/usr/share/icons $out/share/
          substituteInPlace $out/share/applications/t3code.desktop \
            --replace 'Exec=AppRun' 'Exec=t3code-desktop'
        '';
        meta = {
          description = "T3 Code desktop (nightly AppImage repackaged)";
          platforms = ["x86_64-linux" "aarch64-linux"];
          mainProgram = "t3code-desktop";
        };
      };
    });
}
