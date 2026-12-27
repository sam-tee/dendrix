{moduleWithSystem, ...}: {
  flake.modules.nixos.agent-screens = moduleWithSystem ({self', ...}: {
    config,
    hostname,
    lib,
    pkgs,
    username,
    ...
  }: let
    inherit (lib) getExe getExe' mkTsIp singleton;
    inherit (self'.packages) agent-screens;
    inherit (config.environment.variables) CLAUDE_CONFIG_DIR;
    shellHook = "agent-screens/shell-hook.sh";
    # Sessions keep this path, so it has to outlive a system generation.
    mcpServer = "/run/current-system/sw/bin/agent-screens-mcp";
    userUnit = {
      wantedBy = ["default.target"];
      unitConfig.ConditionUser = username;
    };
  in {
    environment = {
      systemPackages = [agent-screens];
      etc = {
        ${shellHook}.source = "${agent-screens}/share/agent-screens/shell-hook.sh";
        "claude-code/managed-settings.d/agent-screens.json".source = (pkgs.formats.json {}).generate "agent-screens.json" {
          hooks.SessionStart = singleton {
            hooks = singleton {
              type = "command";
              command = ''[ -z "$CLAUDE_ENV_FILE" ] || echo '. /etc/${shellHook}' >> "$CLAUDE_ENV_FILE"'';
            };
          };
        };
      };
    };

    fonts.enableDefaultPackages = true;

    # The daemon has to run without anyone logged in.
    users.users.${username}.linger = true;

    systemd = {
      tmpfiles.rules = [
        "d /run/agent-screens 0700 ${username} - -"
        "d /tmp/.X11-unix 1777 root root -"
      ];
      user = {
        services = {
          agent-screens-setup =
            userUnit
            // {
              description = "Create the VNC password and register the desktop MCP server";
              environment = {inherit CLAUDE_CONFIG_DIR;};
              path = [pkgs.claude-code pkgs.jq pkgs.openssl];
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                UMask = "0077";
              };
              script = ''
                conf=$HOME/.config/agent-screens
                mkdir -p "$conf"
                if [ ! -s "$conf/vncpasswd" ]; then
                  openssl rand -base64 6 > "$conf/vnc-password"
                  ${getExe' pkgs.tigervnc "vncpasswd"} -f < "$conf/vnc-password" > "$conf/vncpasswd.new"
                  mv "$conf/vncpasswd.new" "$conf/vncpasswd"
                fi

                # Managed settings can't add a server without hiding the user's own.
                current=$(jq -r '.mcpServers.desktop.command' "$CLAUDE_CONFIG_DIR/.claude.json" 2>/dev/null || true)
                if [ "$current" != ${mcpServer} ]; then
                  claude mcp remove --scope user desktop >/dev/null 2>&1 || true
                  claude mcp add --scope user desktop -- ${mcpServer}
                fi
              '';
            };
          agent-screens =
            userUnit
            // {
              description = "Private screens for agent sessions";
              after = ["agent-screens-setup.service"];
              wants = ["agent-screens-setup.service"];
              # A restart closes every open screen.
              restartIfChanged = false;
              environment.AGENT_SCREENS_ADDRESS = mkTsIp hostname;
              serviceConfig = {
                ExecStart = "${getExe agent-screens} daemon";
                Restart = "on-failure";
                RestartSec = 10;
              };
            };
        };
        # Applies to every agent-screen-<n>.slice.
        slices."agent-screen-" = {
          overrideStrategy = "asDropin";
          sliceConfig = {
            MemoryMax = "6G";
            MemorySwapMax = "1G";
          };
        };
      };
    };
  });
}
