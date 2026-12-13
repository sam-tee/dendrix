{self, ...}: {
  flake.modules.generic = {
    default = self.modules.generic.git;
    git = {
      config,
      username,
      lib,
      pkgs,
      ...
    }: let
      inherit (lib) generators singleton;
      inherit (config.xdg.dirs) homeDir configDir;
    in {
      environment.systemPackages = with pkgs; [delta gh git];
      sops.secrets."gh-token".owner = username;
      sops.templates."gh-hosts.yml" = {
        owner = username;
        mode = "0600";
        path = "${configDir}/gh/hosts.yml";
        content = ''
          github.com:
            user: sam-tee
            oauth_token: ${config.sops.placeholder."gh-token"}
            git_protocol: ssh
        '';
      };
      hjem.extraModules = singleton {
        xdg.config.files = {
          "git/config".text = generators.toGitINI {
            commit.gpgSign = true;
            core.pager = "delta";
            url."ssh://forgejo@${self.services.forgejo.fqdn}/".insteadOf = "https://${self.services.forgejo.fqdn}/";
            delta = {
              navigate = true;
              line-numbers = true;
            };
            diff.colorMoved = "default";
            gpg.format = "ssh";
            gpg.ssh.allowedSignersFile = "${configDir}/git/allowed_signers";
            init.defaultBranch = "main";
            interactive.diffFilter = "delta --color-only";
            merge.conflictStyle = "diff3";
            pull.rebase = true;
            push.autoSetupRemote = true;
            user = {
              name = "Sam Tee";
              email = "sam.tee4@proton.me";
              signingKey = "${homeDir}/.ssh/keys/git-sign.pub";
            };
          };
          # Commits Forgejo signed before moving to the professional domain
          # carry its old noreply address.
          "git/allowed_signers".text = ''
            sam.tee4@proton.me ${self.hosts.git-sign.pubKey}
            noreply@${self.services.forgejo.fqdn},noreply@git.${self.domains.private} ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFLB5k+kDMRyEe/NUsEQLRW9UByATrZXkru8S4DKbsdL
          '';
          "git/ignore".text = ''
            .direnv/
            .devenv/
            result
            result-*
            .venv/
            __pycache__/
            *.py[cod]
            node_modules/
            .DS_Store
          '';
        };
      };
    };
  };
}
