{
  lib,
  self,
  ...
}: let
  inherit (lib) attrValues concatLists concatMap concatMapStringsSep escapeShellArg filter getExe groupBy hasPrefix length listToAttrs mapAttrsToList mkIf mkMerge mkTsIp nameValuePair optionalString removePrefix unique;
  snapshotsKept = 14;
  apps =
    self.hosts
    |> mapAttrsToList (host: {hostType, ...}:
      if hostType != "server"
      then []
      else let
        inherit (self.nixosConfigurations.${host}) config;
      in
        config.homelab.backup
        |> mapAttrsToList (name: app: {
          inherit name host;
          inherit (app) state;
          dumps = app.dumps ++ map (db: "${config.services.postgresqlBackup.location}/${db}.sql.zstd") app.databases;
        }))
    |> concatLists
    |> filter (app: app.state != [] || app.dumps != []);
in {
  flake.modules.nixos = {
    server = {
      config,
      pkgs,
      ...
    }: let
      databases = concatMap (app: app.databases) (attrValues config.homelab.backup);
    in
      mkMerge [
        (mkIf (config.homelab.backup != {}) {
          environment.systemPackages = [pkgs.rsync];
        })
        (mkIf (databases != []) {
          services.postgresqlBackup = {
            enable = true;
            inherit databases;
            compression = "zstd";
          };
        })
      ];

    backup = {
      config,
      hostname,
      pkgs,
      ...
    }: let
      # The `/./` marker makes `--relative` keep only the basename, so
      # `/mnt/data/git` lands in `state/git` rather than `state/mnt/data/git`.
      remotePath = remote: path: escapeShellArg "${remote}:${dirOf path}/./${baseNameOf path}";

      mkPull = {
        name,
        host,
        state,
        dumps,
      }: let
        inherit (self.hosts.${host}) remoteBuilder username;
        remote = "${username}@${mkTsIp host}";
        knownHosts = pkgs.runCommand "${host}-known-hosts" {} ''
          printf '%s ' ${mkTsIp host} > $out
          base64 -d <<< ${remoteBuilder.publicHostKey} >> $out
        '';
        dumpsInState =
          concatMap (s:
            dumps
            |> filter (hasPrefix "${s}/")
            |> map (d: "--exclude=${escapeShellArg "/${baseNameOf s}/${removePrefix "${s}/" d}"}"))
          state;
      in
        pkgs.writeShellApplication {
          name = "backup-pull-${name}";
          runtimeInputs = with pkgs; [coreutils findutils openssh rsync];
          text =
            ''
              dest=${escapeShellArg "${config.homelab.dataDir}/backups/${name}"}
              mkdir -p "$dest"
              chmod 0700 "$dest"

              pull() {
                local rc=0
                rsync --archive --hard-links --numeric-ids --relative \
                  --rsync-path="sudo rsync" \
                  -e "ssh -i ${config.sops.secrets."ssh/${host}".path} -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=${knownHosts}" \
                  "$@" || rc=$?
                # 24: source files vanished mid-transfer, expected for live state.
                if [ "$rc" -ne 0 ] && [ "$rc" -ne 24 ]; then
                  exit "$rc"
                fi
              }
            ''
            + optionalString (state != []) ''
              mkdir -p "$dest/state"
              pull --delete ${toString dumpsInState} \
                ${concatMapStringsSep " " (remotePath remote) state} \
                "$dest/state/"
            ''
            + optionalString (dumps != []) ''
              db="$dest/database"
              today="$(date +%F)"
              partial="$db/$today.partial"
              mkdir -p "$db"
              find "$db" -mindepth 1 -maxdepth 1 -name '*.partial' ! -name "$today.partial" -exec rm -rf {} +

              link_dest=()
              if [ -d "$db/latest" ]; then
                link_dest=(--link-dest="$db/latest")
              fi

              pull --delete "''${link_dest[@]}" \
                ${concatMapStringsSep " " (remotePath remote) dumps} \
                "$partial/"

              rm -rf "''${db:?}/$today"
              mv "$partial" "$db/$today"
              ln -sfn "$today" "$db/latest"

              find "$db" -mindepth 1 -maxdepth 1 -type d -name '????-??-??' \
                | sort | head -n -${toString snapshotsKept} | xargs -r rm -rf
            '';
        };

      notifyFailure = pkgs.writeShellApplication {
        name = "backup-failed";
        runtimeInputs = [pkgs.curl];
        text = ''
          curl -fsS --max-time 15 \
            -H "Title: ${hostname} backup of $1 failed" \
            -H "Priority: high" \
            -H "Tags: warning,floppy_disk" \
            -d "journalctl -u backup-pull-$1 on ${hostname}" \
            "https://${self.services.ntfy.fqdn}/dendrix" >/dev/null
        '';
      };

      forApps = f: listToAttrs (map (app: nameValuePair "backup-pull-${app.name}" (f app)) apps);
    in {
      sshPrivateKeys = map (app: app.host) apps;

      assertions =
        (unique (map (app: app.host) apps)
          |> map (host: {
            assertion = self.hosts.${host}.remoteBuilder.publicHostKey != null;
            message = "backup: host '${host}' needs remoteBuilder.publicHostKey so its SSH host key can be pinned";
          }))
        ++ (groupBy (app: app.name) apps
          |> mapAttrsToList (name: defs: {
            assertion = length defs == 1;
            message = "backup: app '${name}' is defined on several hosts: ${toString (map (app: app.host) defs)}";
          }))
        ++ concatMap ({
          name,
          state,
          dumps,
          ...
        }:
          map (paths: {
            assertion = length (unique (map baseNameOf paths)) == length paths;
            message = "backup: app '${name}' has paths with clashing basenames: ${toString paths}";
          }) [state dumps])
        apps;

      systemd = {
        services =
          forApps (app: {
            description = "Pull ${app.name} backups from ${app.host}";
            after = ["network-online.target" "tailscaled.service"];
            wants = ["network-online.target"];
            onFailure = ["backup-failed@${app.name}.service"];
            restartIfChanged = false;
            startLimitBurst = 3;
            startLimitIntervalSec = 2 * 60 * 60;
            serviceConfig = {
              Type = "oneshot";
              ExecStart = getExe (mkPull app);
              Restart = "on-failure";
              RestartMode = "direct";
              RestartSec = "15min";
              Nice = 19;
              CPUSchedulingPolicy = "idle";
              IOSchedulingClass = "idle";
            };
          })
          // {
            "backup-failed@" = {
              description = "Notify ntfy that the backup of %i failed";
              serviceConfig = {
                Type = "oneshot";
                ExecStart = "${getExe notifyFailure} %i";
              };
            };
          };

        timers = forApps (_: {
          wantedBy = ["timers.target"];
          timerConfig = {
            OnCalendar = "*-*-* 03:00:00";
            Persistent = true;
            RandomizedDelaySec = "15min";
          };
        });
      };
    };
  };
}
