# deploy-py

Bootstraps a NixOS host from a flake with
[nixos-anywhere](https://github.com/nix-community/nixos-anywhere): it
scans the target's SSH host key (asking you to confirm it unless `--yes`),
converts it to an age key with `ssh-to-age`, enrols it in the flake's
`.sops.yaml` and runs `sops updatekeys` on its `secrets.yaml`, commits both
to the flake checkout (pushing is left to you), then installs the
`nixosConfigurations.<host>` output onto the target.

```
usage: deploy-py [-h] --host HOST [--flake FLAKE] [--target TARGET]
                 [--port PORT] [--remote] [--yes]
                 [--secrets-rule-index SECRETS_RULE_INDEX]
```

`--flake/-F` defaults to `$NH_FLAKE`.

## Nix

```sh
nix run git+https://git.samtee.party/sam-tee/deploy-py.git -- --help
```

The flake exposes `packages.<system>.default` and `overlays.default`.
