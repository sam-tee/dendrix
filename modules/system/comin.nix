{
  inputs,
  self,
  ...
}: {
  flake.modules.nixos.server = {
    hostname,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) getExe mkIf;
    notify = pkgs.writeShellApplication {
      name = "comin-ntfy";
      runtimeInputs = [pkgs.curl];
      text = ''
        status="''${COMIN_STATUS:-}"
        sha="''${COMIN_GIT_SHA:-unknown}"
        phase="''${COMIN_PHASE:-}"
        case "$phase/$status" in
          deploy/done)
            title="${hostname} deployed"
            priority="low"
            tags="rocket"
            ;;
          deploy/failed | build/failed)
            title="${hostname} $phase failed"
            priority="high"
            tags="warning,x"
            ;;
          *) exit 0 ;;
        esac
        body="''${sha:0:8} ''${COMIN_GIT_MSG%%$'\n'*}"
        if [ -n "''${COMIN_ERROR_MSG:-}" ]; then
          body="$body"$'\n'"$COMIN_ERROR_MSG"
        fi
        curl -fsS --max-time 15 \
          -H "Title: $title" \
          -H "Priority: $priority" \
          -H "Tags: $tags" \
          -d "$body" \
          "https://${self.services.ntfy.fqdn}/dendrix" >/dev/null || true
      '';
    };
    retireSystemProfile = pkgs.writeShellApplication {
      name = "comin-retire-system-profile";
      runtimeInputs = [pkgs.coreutils];
      text = ''
        profiles=/nix/var/nix/profiles
        comin="$profiles/system-profiles/comin"
        if [ ! -L "$profiles/system" ] || [ ! -L "$comin" ]; then
          exit 0
        fi
        if [ "$(readlink -f "$profiles/system")" = "$(readlink -f "$comin")" ] ||
          [ "$(stat -c %Y "$comin")" -le "$(stat -c %Y "$profiles/system")" ]; then
          exit 0
        fi
        rm -f "$profiles/system" "$profiles"/system-*-link
        "$comin/bin/switch-to-configuration" boot
      '';
    };
    postDeploy = pkgs.writeShellApplication {
      name = "comin-post-deploy";
      runtimeInputs = [pkgs.systemd];
      text = ''
        status=0
        if [ "''${COMIN_STATUS:-}" = "done" ]; then
          systemd-cat -t comin-retire-system-profile ${getExe retireSystemProfile} || status=$?
        fi
        ${getExe notify}
        exit "$status"
      '';
    };
  in {
    imports = [inputs.comin.nixosModules.comin];
    services.comin = mkIf self.hosts.${hostname}.autoDeploy {
      enable = true;
      package = inputs.comin.packages.${pkgs.stdenv.hostPlatform.system}.comin;
      remotes = [
        {
          name = "origin";
          # Straight to Forgejo over the tailnet, so a broken DNS record, cert
          # or Caddy config can't stop hosts pulling the deploy that fixes it.
          url = "${self.services.forgejo.upstream}/sam-tee/dendrix.git";
          branches.main.name = "deploy";
        }
      ];
      buildAttemptsLimit = 3;
      retention = {
        deployment_boot_entry_capacity = 2;
        deployment_successful_capacity = 2;
        deployment_any_capacity = 4;
      };
      postBuildCommand = getExe notify;
      postDeploymentCommand = getExe postDeploy;
      exporter.listen_address = "127.0.0.1";
    };
  };
}
