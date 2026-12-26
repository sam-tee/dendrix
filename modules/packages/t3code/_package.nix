{
  lib,
  stdenv,
  cloudflared,
  symlinkJoin,
  makeBinaryWrapper,
  enableAntigravity ? false,
  antigravity-cli,
  enableAzureDevOps ? false,
  azure-cli,
  azure-cli-extensions,
  enableBitbucket ? false,
  bitbucket-cli,
  enableClaude ? false,
  claude-code,
  enableCodex ? true,
  codex,
  enableCursor ? false,
  code-cursor,
  enableCursorCli ? false,
  cursor-cli,
  enableGitHub ? true,
  gh,
  enableGit ? true,
  git,
  enableGitLab ? false,
  glab,
  enableJujutsu ? false,
  jujutsu,
  enableOpencode ? false,
  opencode,
  enableTelemetry ? false,
  t3code-unwrapped,
}: let
  inherit (lib) boolToString concatLists escapeShellArgs getExe makeBinPath mapAttrsToList optionalString optionals;

  runtimePackages =
    optionals enableAntigravity [antigravity-cli]
    ++ optionals enableAzureDevOps [(azure-cli.withExtensions [azure-cli-extensions.azure-devops])]
    ++ optionals enableBitbucket [bitbucket-cli]
    ++ optionals enableClaude [claude-code]
    ++ optionals enableCodex [codex]
    ++ optionals enableCursor [code-cursor]
    ++ optionals enableCursorCli [cursor-cli]
    ++ optionals enableGitHub [gh]
    ++ optionals enableGit [git]
    ++ optionals enableGitLab [glab]
    ++ optionals enableJujutsu [jujutsu]
    ++ optionals enableOpencode [opencode];

  environment = {
    T3CODE_CLOUDFLARED_PATH = getExe cloudflared;
    # Upstream has no setting to turn telemetry off, so opt out by default.
    # https://github.com/pingdotgg/t3code/issues/1397
    T3CODE_TELEMETRY_ENABLED = boolToString enableTelemetry;
    # The bundled electron-updater would try to replace the read-only store copy.
    T3CODE_DISABLE_AUTO_UPDATE = "true";
  };

  wrapperArgs =
    optionals (runtimePackages != []) ["--prefix" "PATH" ":" (makeBinPath runtimePackages)]
    ++ concatLists (mapAttrsToList (name: value: ["--set-default" name value]) environment);
in
  symlinkJoin {
    pname = "t3code";
    inherit (t3code-unwrapped) version;
    __structuredAttrs = true;
    strictDeps = true;

    paths = [t3code-unwrapped];

    nativeBuildInputs = [makeBinaryWrapper];

    postBuild =
      ''
        for program in "$out/bin"/*; do
          wrapProgram "$program" ${escapeShellArgs wrapperArgs}
        done
      ''
      # A symlink farm inside the bundle breaks its code signature.
      + optionalString stdenv.hostPlatform.isDarwin ''
        rm -rf "$out/Applications"
        ln -s ${t3code-unwrapped}/Applications "$out/Applications"
      '';

    passthru =
      t3code-unwrapped.passthru
      // {
        unwrapped = t3code-unwrapped;
        # Dock and Finder launches bypass the bin/ wrappers, so darwin hosts
        # also export these through launchd.
        inherit environment;
      };

    inherit (t3code-unwrapped) meta;
  }
