# Commands

## Format all Nix files:

```sh
nix fmt .
```

## Check all Nix files:

```sh
nix flake check
```

## Build/check a NixOS configuration:

```sh
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel
```

## Build a package:

```sh
nix build .#packages.<system>.<package>
```

Use the system matching the machine you are building on, falling back to
`x86_64-linux` if a package is unavailable for your system.

## Switch a NixOS host:

```sh
sudo nixos-rebuild switch --flake ~/dendrix#<hostname>
```

## Install a new host (deploy-py):

Add `"deploy"` to `hosts.<hostname>.modules` first. The host then builds
only the minimal `deploy` bundle (`modules/system/deploy.nix`: ssh, user
with its sops password, networking, tailscale, locale, nix settings, disko)
plus `boot`, `<hostname>Hardware` and `<hostname>Disko`. Every other module,
including `default`, `server` and `nixos.<hostname>`, is skipped, so the
install copies a small closure instead of the full system.

The bundle ships only the firmware the existing hosts' Wi-Fi and GPU chips
load (the list in `modules/system/deploy.nix`), not all of `linux-firmware`.
When installing a new machine, add its chips' firmware there first, or it may
come up without Wi-Fi.

```sh
deploy-py -H <hostname> -T nixos@<installer-ip>
```

Once it boots, run `sudo tailscale up` on the host, remove `"deploy"`
from its modules, then deploy the full config with `nhw` (below).

## Deploy a remote host:

```sh
nhw -H <hostname> -R
```

Hosts with `autoDeploy` (default: servers) run [comin](https://github.com/nlewo/comin)
(`modules/system/comin.nix`) and deploy themselves from the `deploy` branch,
which CI force-pushes to the built `main` commit after a successful build
and cache push (comin ignores it if it ever moves backwards).
Results are posted to the `dendrix` ntfy topic, alongside CI. Set
`hosts.<name>.autoDeploy = false` to opt a server out.

To trial a commit on one server without a boot entry, push it on top of
`deploy` to `testing-<hostname>`:

```sh
git push origin HEAD:testing-<hostname>
```

Manual `nhw` deploys to these hosts are replaced by the next commit comin
deploys.

## CI runs and logs (Forgejo Actions):

CI runs on `git.samtee.party` (not GitHub, so `gh` does not work):

- `.forgejo/workflows/check.yml` runs on pull requests: `nix flake check`
  and a build of all Linux packages and systems, without pushing to the
  cache.
- `.forgejo/workflows/cache.yml` runs on pushes to `main` and
  `testing-*`, nightly and on manual dispatch: builds and pushes to the
  Attic cache, syncs generated docs, updates the lock file (nightly) and
  releases `main` to the `deploy` branch.

`scripts/ci-logs.sh` uses `$FORGEJO_TOKEN` or the `fj auth login` token
(from `$XDG_DATA_HOME/forgejo-cli/keys.json`, falling back to
`~/Library/Application Support/forgejo-cli.forgejo-cli/keys.json` on macOS).

```sh
scripts/ci-logs.sh list [N]               # recent runs with status
scripts/ci-logs.sh <run|latest|failed>    # job logs (ANSI/timestamps stripped, --raw to keep)
```
