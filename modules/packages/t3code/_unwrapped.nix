{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  appimageTools,
  autoPatchelfHook,
  installShellFiles,
  makeWrapper,
  symlinkJoin,
  unzip,
  vulkan-loader,
  sources,
  appName,
}: let
  inherit (lib) optionalString optionals removeSuffix;
  inherit (stdenv.hostPlatform) isDarwin isLinux system;

  inherit (sources) version;
  assets = sources.assets.${system} or (throw "t3code: no release assets for ${system}");
  fetchAsset = asset:
    fetchurl {
      url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/${asset.name}";
      inherit (asset) hash;
    };

  meta = {
    description = "Minimal web GUI for coding agents (official release builds)";
    homepage = "https://t3.codes";
    downloadPage = "https://t3.codes/download";
    changelog = "https://github.com/pingdotgg/t3code/releases/tag/v${version}";
    license = lib.licenses.mit;
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    platforms = builtins.attrNames sources.assets;
    mainProgram = "t3code-desktop";
  };

  cli = stdenv.mkDerivation {
    pname = "t3code-cli";
    inherit version meta;
    src = fetchAsset assets.cli;
    sourceRoot = removeSuffix ".tar.gz" assets.cli.name;

    nativeBuildInputs = [installShellFiles] ++ optionals isLinux [autoPatchelfHook];
    # vulkan-loader: @transcribe-cpp ships a Vulkan ggml backend
    # (libggml-vulkan.so); drivers are found at runtime via /run/opengl-driver.
    buildInputs = optionals isLinux [stdenv.cc.cc.lib vulkan-loader];
    # node_modules ships musl prebuilds next to the glibc ones; they are
    # never loaded on NixOS, so their libc dependency can stay unresolved.
    autoPatchelfIgnoreMissingDeps = ["libc.musl-*.so.1"];
    # Patched by hand in installPhase so `t3 --completions` can run before
    # fixup.
    dontAutoPatchelf = true;
    dontStrip = true;
    # Fixup would re-sign the binaries ad hoc on darwin, dropping upstream's
    # Developer ID signature.
    dontFixup = isDarwin;

    installPhase = ''
      runHook preInstall
      mkdir -p $out/libexec/t3 $out/bin
      cp -r . $out/libexec/t3/
      ln -s $out/libexec/t3/t3 $out/bin/t3
      ${optionalString isLinux "autoPatchelf $out"}
      ${optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
        for shell in bash fish zsh; do
          installShellCompletion --cmd t3 --"$shell" <(HOME="$TMPDIR" $out/bin/t3 --completions "$shell")
        done
      ''}
      runHook postInstall
    '';
  };

  desktop =
    if isDarwin
    then
      stdenvNoCC.mkDerivation {
        pname = "t3code-desktop";
        inherit version meta;
        src = fetchAsset assets.desktop;
        nativeBuildInputs = [makeWrapper unzip];
        dontUnpack = true;
        # The app's Developer ID signature is what keeps its Keychain ACL
        # (t3code Safe Storage) and TCC grants valid across updates; fixup
        # would strip and re-sign it ad hoc.
        dontFixup = true;
        installPhase = ''
          runHook preInstall
          mkdir -p $out/Applications
          unzip -q $src -d $out/Applications
          if [ ! -d "$out/Applications/${appName}.app" ]; then
            echo "expected ${appName}.app in ${assets.desktop.name}, found:" $out/Applications/* >&2
            exit 1
          fi
          makeWrapper "$out/Applications/${appName}.app/Contents/MacOS/${appName}" $out/bin/t3code-desktop
          runHook postInstall
        '';
      }
    else let
      src = fetchAsset assets.desktop;
      contents = appimageTools.extract {
        pname = "t3code-desktop";
        inherit version src;
      };
    in
      appimageTools.wrapType2 {
        pname = "t3code-desktop";
        inherit version src meta;
        extraInstallCommands = ''
          install -m 444 -D ${contents}/t3code.desktop $out/share/applications/t3code.desktop
          cp -r ${contents}/usr/share/icons $out/share/
          substituteInPlace $out/share/applications/t3code.desktop \
            --replace-fail 'Exec=AppRun' 'Exec=t3code-desktop'
        '';
      };
in
  symlinkJoin {
    pname = "t3code-unwrapped";
    inherit version meta;
    paths = [cli desktop];
    # A symlink farm inside the bundle breaks its code signature, so link the
    # whole Applications directory instead.
    postBuild = optionalString isDarwin ''
      rm -rf $out/Applications
      ln -s ${desktop}/Applications $out/Applications
    '';
    passthru = {inherit appName cli desktop;};
  }
