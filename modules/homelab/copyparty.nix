{self, ...}: {
  flake.modules.nixos.copyparty = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) concatMapStringsSep getExe;
    inherit (config.homelab) caddyIP group machineIP user dataDir;
    inherit (config.sops) placeholder templates;
    inherit (self.services.copyparty) port;
    stateDir = "/var/lib/copyparty";
    # Only these are shared: the rest of dataDir holds the private state of
    # other services running as the same user.
    sharedFolders = ["Documents" "books" "media" "unsorted"];
    mkVolume = folder: ''
      [/${folder}]
        ${dataDir}/${folder}
        accs:
          rwmd: sam, media
          a: media
        flags:
          e2d
    '';
  in {
    sops = {
      secrets = {
        "copy/samPwd" = {};
        "copy/mediaPwd" = {};
      };
      templates."copyparty.conf" = {
        restartUnits = ["copyparty.service"];
        content = ''
          [global]
            i: ${machineIP}
            p: ${toString port}
            no-reload
            http-only
            hist: ${stateDir}/hist
            chmod-f: 664
            chmod-d: 775
            rproxy: -1
            xff-hdr: x-forwarded-for
            xff-src: ${caddyIP}

          [accounts]
            sam: ${placeholder."copy/samPwd"}
            media: ${placeholder."copy/mediaPwd"}

          [groups]
            admin: media
            users: sam, media

          ${concatMapStringsSep "\n" mkVolume sharedFolders}
        '';
      };
    };
    environment.systemPackages = [pkgs.copyparty];
    systemd.services.copyparty = {
      description = "copyparty file server";
      wantedBy = ["multi-user.target"];
      waitForTailscaleIP = true;
      environment = {
        PYTHONUNBUFFERED = "true";
        XDG_CONFIG_HOME = stateDir;
      };
      serviceConfig = {
        ExecStart = "${getExe pkgs.copyparty} -c %d/copyparty.conf";
        LoadCredential = "copyparty.conf:${templates."copyparty.conf".path}";
        User = user;
        Group = group;
        StateDirectory = "copyparty";
        StateDirectoryMode = "0700";
        WorkingDirectory = stateDir;
        LimitNOFILE = 4096;
        UMask = "0077";
        # An empty root filesystem, so the service only sees the paths bound below.
        TemporaryFileSystem = "/:ro";
        BindPaths = map (folder: "${dataDir}/${folder}") sharedFolders;
        BindReadOnlyPaths = [
          "/nix/store"
          "-/etc/resolv.conf"
          "-/etc/nsswitch.conf"
          "-/etc/group"
          "-/etc/hosts"
          "-/etc/localtime"
        ];
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        NoNewPrivileges = true;
        PrivateDevices = true;
        PrivateMounts = true;
        PrivateTmp = true;
        ProcSubset = "pid";
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectProc = "invisible";
        RemoveIPC = true;
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
      };
    };
  };
}
