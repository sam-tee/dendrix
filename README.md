# deploy-py

Bootstraps a NixOS host from a flake with
[nixos-anywhere](https://github.com/nix-community/nixos-anywhere): it
scans the target's SSH host key, converts it to an age key with
`ssh-to-age`, enrols it in `.sops.yaml` and runs `sops updatekeys`
(committing and pushing the secrets repo), then installs the
`nixosConfigurations.<host>` output onto the target.

```
usage: deploy-py [-h] --host HOST [--flake FLAKE] [--secrets SECRETS]
                 [--target TARGET] [--port PORT] [--remote] [--yes]
                 [--secrets-rule-index SECRETS_RULE_INDEX]
```

## Nix

```sh
nix run git+https://git.samtee.party/sam-tee/deploy-py.git -- --help
```

The flake exposes `packages.<system>.default` and `overlays.default`.
