{
  flake.modules.generic.default = {
    config,
    lib,
    options,
    pkgs,
    username,
    ...
  }: let
    inherit (lib) attrValues concatMapAttrsStringSep concatMapStringsSep escapeShellArg groupBy literalExpression mapAttrs mkIf mkJsonMerge mkMerge mkOption mkOrder optionalAttrs platformFromOptions;
    inherit (lib.types) attrsOf enum str strMatching submodule;
    cfg = config.mutableJson;
    userFiles = groupBy (file: file.user) (attrValues cfg);
    userScripts =
      userFiles
      |> mapAttrs (user: files:
        pkgs.writeShellScript "mutable-json-${user}" ''
          status=0
          ${concatMapStringsSep "\n" (file: "${mkJsonMerge pkgs file} || status=1")
            (map (file: removeAttrs file ["user"]) files)}
          exit $status
        '');
    runAs = runner:
      concatMapAttrsStringSep "\n" (user: script: ''
        ${runner user} ${script} \
          || echo "warning: failed to apply mutableJson files for ${user}" >&2
      '')
      userScripts;
    stampDir = "/var/lib/mutable-json";
    runOnLinux =
      concatMapAttrsStringSep "\n" (user: script: let
        stamp = escapeShellArg "${stampDir}/${user}";
        allPresent = concatMapStringsSep " && " (file: "-s ${escapeShellArg file.path}") userFiles.${user};
      in ''
        if [[ -n ''${NIXOS_ACTION:-} || "$(cat ${stamp} 2>/dev/null)" != ${script} ]] || ! [[ ${allPresent} ]]; then
          if ${pkgs.util-linux}/bin/runuser -u ${user} -- ${script}; then
            mkdir -p ${stampDir} && echo ${script} > ${stamp}
          else
            echo "warning: failed to apply mutableJson files for ${user}" >&2
          fi
        fi
      '')
      userScripts;
    inherit (platformFromOptions options) isDarwin isLinux;
  in {
    options.mutableJson = mkOption {
      default = {};
      description = ''
        JSON files the owning app can rewrite, with declared settings merged in
        on every switch (or written once, with `mode = "seed"`), for apps
        that break on read-only hjem symlinks. See `lib.mkJsonMerge`. On
        NixOS, boot activation only merges when the declared files changed
        since the last merge or a file is missing.
      '';
      type = attrsOf (submodule ({name, ...}: {
        options = {
          user = mkOption {
            type = str;
            default = username;
            defaultText = literalExpression "username";
            description = "User that owns the file and runs the merge.";
          };
          path = mkOption {
            type = str;
            description = "Absolute path of the JSON file.";
          };
          settings = mkOption {
            inherit ((pkgs.formats.json {})) type;
            description = "Value merged into the file.";
          };
          mode = mkOption {
            type = enum ["merge" "seed"];
            default = "merge";
            description = ''
              `merge` applies {option}`operation` on every switch, so
              declared keys win and app-written keys are kept (keys later
              removed from Nix stay in the file). `seed` only writes missing
              or empty files.
            '';
          };
          operation = mkOption {
            type = str;
            default = "$current * $nix";
            example = "$current + $nix | unique_by(.key)";
            description = "jq expression combining `$current` (file) and `$nix` (settings).";
          };
          fileMode = mkOption {
            type = strMatching "[0-7]{3,4}";
            default = "600";
            description = "Permissions for a newly created file. Existing files keep theirs.";
          };
          name = mkOption {
            type = str;
            default = name;
            internal = true;
          };
        };
      }));
    };

    config = mkIf (cfg != {}) (mkMerge [
      (optionalAttrs isLinux {
        system.activationScripts.mutable-json = {
          deps = ["users"];
          text = runOnLinux;
        };
      })
      (optionalAttrs isDarwin {
        system.activationScripts.postActivation.text = mkOrder 2000 (runAs (user: "/usr/bin/sudo -u ${user}"));
      })
    ]);
  };
}
