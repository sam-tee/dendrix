{moduleWithSystem, ...}: {
  flake.modules.nixos.server = moduleWithSystem ({self', ...}: {lib, ...}: let
    inherit (lib) getExe;
  in {
    systemd.services.disk-clean = {
      description = "Delete store paths older than 1d";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${getExe self'.packages.nhw} clean --keep-since 1d";
      };
    };

    systemd.timers.disk-clean = {
      description = "Daily disk clean, keeping the last day";
      wantedBy = ["timers.target"];
      # 05:00 local, clear of the 00:00 UTC cache run and the Monday 03:00 UTC ISO build on the runner.
      timerConfig = {
        OnCalendar = "*-*-* 05:00:00";
        RandomizedDelaySec = "30min";
        Persistent = true;
        Unit = "disk-clean.service";
      };
    };
  });
}
