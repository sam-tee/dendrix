{inputs, ...}: {
  # Opt-in per host. Gives each Claude Code session a private X screen with
  # tools to look, click and type, watchable over VNC on the tailnet.
  flake.modules.nixos.agent-screens = {
    config,
    lib,
    pkgs,
    username,
    ...
  }: let
    inherit (lib) hiPrio mkOption;
    inherit (lib.types) attrsOf bool package str;
    inherit (config.t3os.packages) runtime;
    inherit (config.environment.variables) CLAUDE_CONFIG_DIR;
    shellHook = "${runtime.stable}/lib/t3os/agent-shell.sh";
    runtimeDir = "/run/user/${toString config.users.users.${username}.uid}";
  in {
    imports = ["${inputs.t3os-nix}/modules/screens.nix"];

    # The rest of t3os-nix would take over the firewall, updates and T3 Code,
    # so only its screen module is imported, with the options that one reads.
    options.t3os = {
      enable = mkOption {
        type = bool;
        default = true;
        description = "Whether to run the agent screens.";
      };
      user = mkOption {
        type = str;
        default = username;
        description = "User whose agents get screens.";
      };
      packages = mkOption {
        type = attrsOf package;
        default.runtime = pkgs.callPackage "${inputs.t3os-nix}/nix/runtime.nix" {src = inputs.t3os;};
        description = "Packages the screen module reads.";
      };
    };

    config = {
      environment = {
        systemPackages = [
          pkgs.imagemagick
          (hiPrio (pkgs.python3.withPackages (python: [python.pillow python.pyatspi python.pygobject3])))
        ];
        etc."claude-code/managed-settings.d/agent-screens.json".source = (pkgs.formats.json {}).generate "agent-screens.json" {
          env.T3OS_AGENT = "claude";
          hooks.SessionStart = [
            {
              hooks = [
                {
                  type = "command";
                  command = ''echo '. ${shellHook}' >> "$CLAUDE_ENV_FILE"'';
                }
              ];
            }
          ];
        };
      };

      # The screens are user services, but T3 Code is a system service and has
      # no user session of its own to reach them through.
      users.users.${username}.linger = true;
      programs.t3code.service.environment.XDG_RUNTIME_DIR = runtimeDir;
      systemd.user.services.t3os-setup.environment = {inherit CLAUDE_CONFIG_DIR;};
      services.tailscale.extraSetFlags = ["--operator=${username}"];
    };
  };
}
