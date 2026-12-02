{
  self,
  moduleWithSystem,
  ...
}: let
  svc = self.services.cliproxyapi;
  baseURL = "http://${svc.host}.${self.tailnet}:${toString svc.port}";
  secret = "cliproxyapi-key";
  goSecret = "opencode-go-key";
  claudeFile = "claude-code/managed-settings.d/dendrix.json";
  opencodeFile = "opencode/opencode.json";
  browserHosts = ["a3" "mba"];
  browseEnv.OPENCODE_BROWSER_AUTO_UPDATE = "off";
  # Agents must not spawn their own relay, or the relay service crash-loops on the taken port
  agentBrowseEnv = browseEnv // {OPENCODE_BROWSER_AUTOSTART = "0";};
in {
  flake.modules = {
    generic = {
      default = self.modules.generic.ai;
      ai = moduleWithSystem ({self', ...}: {
        config,
        lib,
        pkgs,
        username,
        ...
      }: let
        inherit (lib) concatMapAttrsStringSep escapeShellArgs genAttrs getExe listToAttrs mapAttrs' nameValuePair optional removePrefix singleton toShellVar;
        inherit (lib.filesystem) listFilesRecursive;
        inherit (self.cosmetic) fonts theme;
        keyFile = config.sops.secrets.${secret}.path;
        cat = "${pkgs.coreutils}/bin/cat";
        json = pkgs.formats.json {};
        toml = pkgs.formats.toml {};
        skillFiles =
          listToAttrs (map (f: nameValuePair (removePrefix "${toString ./skills}/" (toString f)) f)
            (listFilesRecursive ./skills))
          // {
            "ui-configuration/theme.toml" = toml.generate "theme.toml" theme.attrs;
            "ui-configuration/SKILL.md" = pkgs.replaceVars ./skills/ui-configuration/SKILL.md {
              monoFont = fonts.mono.name;
              uiFont = fonts.ui.name;
            };
          };
        agentFiles = dir: instructions:
          {"${dir}/${instructions}".source = ./AGENTS.md;}
          // mapAttrs' (rel: source: nameValuePair "${dir}/skills/${rel}" {inherit source;}) skillFiles;
        remoteBrowse = "${concatMapAttrsStringSep " " toShellVar agentBrowseEnv} /run/current-system/sw/bin/browse";
        browseOrHeadless = pkgs.writeShellApplication {
          name = "browse-or-headless";
          runtimeInputs = with pkgs; [jq openssh playwright-mcp];
          # -n keeps the probe from swallowing the MCP client's first messages on stdin
          text = ''
            for host in ${escapeShellArgs browserHosts}; do
              if ssh -n -o BatchMode=yes -o ConnectTimeout=3 "$host" ${remoteBrowse} status --json 2>/dev/null \
                | jq -e .extension.connected >/dev/null; then
                exec ssh -T -o BatchMode=yes -o ServerAliveInterval=30 "$host" ${remoteBrowse} mcp
              fi
            done
            exec playwright-mcp --headless --output-dir "''${XDG_CACHE_HOME:-$HOME/.cache}/playwright-mcp"
          '';
        };
        browseMcp =
          if config.programs.helium.enable
          then {
            command = getExe self'.packages.browse;
            args = ["mcp"];
          }
          else {
            command = getExe browseOrHeadless;
            args = [];
          };
      in {
        hjem.extraModules = singleton {
          xdg.config.files =
            agentFiles "claude" "CLAUDE.md"
            // agentFiles "codex" "AGENTS.md"
            // agentFiles "opencode" "AGENTS.md";
        };
        mutableJson.claude-mcp = {
          path = "${config.environment.variables.CLAUDE_CONFIG_DIR}/.claude.json";
          settings.mcpServers.browse =
            browseMcp
            // {
              type = "stdio";
              env = agentBrowseEnv;
            };
        };
        sops.secrets = genAttrs [secret goSecret] (_: {owner = username;});
        sops.templates."opencode-auth.json" = {
          owner = username;
          mode = "0600";
          path = "${config.xdg.dirs.dataDir}/opencode/auth.json";
          content = builtins.toJSON {
            opencode-go = {
              type = "api";
              key = config.sops.placeholder.${goSecret};
            };
          };
        };
        environment = {
          variables = {
            CLAUDE_CONFIG_DIR = "${config.xdg.dirs.configDir}/claude";
            CODEX_HOME = "${config.xdg.dirs.configDir}/codex";
          };
          systemPackages = with pkgs; [antigravity-acp muse-code] ++ optional config.programs.helium.enable self'.packages.browse;
          etc = {
            ${claudeFile}.source = json.generate "claude-managed-settings.json" {
              env = {
                ANTHROPIC_BASE_URL = baseURL;
                DISABLE_AUTOUPDATER = "1";
              };
              promptCacheTtl = "1h";
              apiKeyHelper = "${cat} ${keyFile}";
              permissions.defaultMode = "auto";
              theme = "dark-ansi";
              autoMemoryEnabled = false;
              switchModelsOnFlag = false;
              pluginConfigs."cc-plugin-agents-md@builtin".options.instructionFiles = "claude-md-or-agents-md";
            };
            ${opencodeFile}.source = json.generate "opencode.json" {
              "$schema" = "https://opencode.ai/config.json";
              autoupdate = false;
              mcp.browse = {
                type = "local";
                command = [browseMcp.command] ++ browseMcp.args;
                environment = agentBrowseEnv;
              };
            };
            "codex/config.toml".source = toml.generate "codex-config.toml" {
              check_for_update_on_startup = false;
              mcp_servers.browse =
                browseMcp
                // {
                  env = agentBrowseEnv;
                  startup_timeout_sec = 20;
                };
              model_provider = "cliproxyapi";
              model_providers.cliproxyapi = {
                name = "CLIProxyAPI";
                base_url = "${baseURL}/v1";
                wire_api = "responses";
                requires_openai_auth = false;
                supports_websockets = true;
                auth = {
                  command = cat;
                  args = [keyFile];
                };
              };
            };
          };
        };
      });
    };

    nixos = {
      default = self.modules.nixos.ai;
      ai = moduleWithSystem ({self', ...}: {
        config,
        lib,
        ...
      }: let
        inherit (lib) getExe mkIf;
      in {
        systemd.user.services.browse-relay = mkIf config.programs.helium.enable {
          description = "browse relay, kept running so agents on headless hosts can find this browser";
          wantedBy = ["default.target"];
          environment = browseEnv;
          serviceConfig = {
            ExecStart = "${getExe self'.packages.browse} serve";
            Restart = "always";
            RestartSec = 5;
          };
        };
      });
    };

    darwin = {
      default = self.modules.darwin.ai;
      ai = moduleWithSystem ({self', ...}: {
        config,
        lib,
        ...
      }: let
        inherit (lib) getExe mkIf;
        claudeDir = "/Library/Application Support/ClaudeCode/managed-settings.d";
        opencodeDir = "/Library/Application Support/opencode";
        inherit (config.environment.variables) CLAUDE_CONFIG_DIR CODEX_HOME;
      in {
        launchd.user.agents.ai-env = {
          script = ''
            /bin/launchctl setenv CLAUDE_CONFIG_DIR "${CLAUDE_CONFIG_DIR}"
            /bin/launchctl setenv CODEX_HOME "${CODEX_HOME}"
          '';
          serviceConfig.RunAtLoad = true;
        };
        launchd.user.agents.browse-relay = mkIf config.programs.helium.enable {
          serviceConfig = {
            ProgramArguments = [(getExe self'.packages.browse) "serve"];
            EnvironmentVariables = browseEnv;
            KeepAlive = true;
            RunAtLoad = true;
          };
        };
        system.activationScripts.postActivation.text = ''
          mkdir -p "${claudeDir}" "${opencodeDir}"
          install -m 644 /etc/${claudeFile} "${claudeDir}/dendrix.json"
          ln -sfn /etc/${opencodeFile} "${opencodeDir}/opencode.json"
        '';
      });
    };
  };
}
