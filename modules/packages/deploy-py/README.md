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
                 [--secrets-rule-index SECRETS_RULE_INDEX] [--no-copy-wifi]
```

`--flake/-F` defaults to `$NH_FLAKE`.

## Wi-Fi connections

When the target is a NixOS installer with saved NetworkManager Wi-Fi
connections (`type=wifi` in `/etc/NetworkManager/system-connections`),
deploy-py copies them into the installed system, so a Wi-Fi-only machine
comes back online after the reboot. To do so it runs nixos-anywhere with
`--phases kexec,disko,install`, copies the connections from the installer's
`/etc` to `/mnt/etc` on the installer itself (root-owned, mode `0600`), and
then reboots the machine as nixos-anywhere's reboot phase would. The
pre-shared keys never leave the device, and are never printed.

Wired, VPN and other profiles are not copied, nor are connections the
installed system already has. If its
`/etc/NetworkManager/system-connections` is managed by the configuration
(a symlink), nothing is copied. Targets that aren't installers, or have no
Wi-Fi connections, are deployed as before.

Listing and copying the connections needs root, through the `--target`
user's passwordless `sudo` (unless that user is root). The list is fetched
before the secrets are committed, so a failure there leaves the flake
untouched. Pass `--no-copy-wifi` to skip all of this.

## Nix

```sh
nix run git+https://git.samtee.party/sam-tee/deploy-py.git -- --help
```

The flake exposes `packages.<system>.default` and `overlays.default`.
