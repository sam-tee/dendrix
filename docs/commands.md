# Commands

## Format all Nix files:

```sh
nix fmt .
```

## Lint all Nix files:

```sh
nix run .#lint
```

Builds every flake check for the current system (alejandra, statix,
deadnix, the DNS config and the nixvim config) without evaluating any
host configuration.

## Full flake check:

```sh
nix flake check
```

Also evaluates every host configuration, so it is much slower. CI does
not run it: it builds `ciJobs.<system>` instead (below).

## Build what CI builds:

```sh
nix run nixpkgs#nix-fast-build -- --flake .#ciJobs.<system> --skip-cached --no-link
```

`ciJobs.<system>` (`modules/ci.nix`) holds that system's checks,
packages (including every host toplevel) and dev shells, so one
evaluation covers everything CI checks for it.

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

The bundle and the installer ISO ship only the firmware the existing
hosts' Wi-Fi and GPU chips load (the list in `modules/system/firmware.nix`),
not all of `linux-firmware`. When installing a new machine, add its chips'
firmware there first, or it may come up without Wi-Fi.

For x86_64 machines, boot the dendrix installer ISO (host `iso`,
`hosts/iso.nix`, built by `mkIso` on top of the shared
`modules/system/installer.nix`), from the latest `installer-*` release
on Forgejo or built locally:

```sh
nix build .#nixosConfigurations.iso.config.system.build.isoImage
```

then, from another machine:

```sh
deploy-py -H <hostname> -T iso@<installer-ip>
```

Its `iso` user accepts only the `iso` host's `pubKey` (private half in
the `ssh/iso` secret), which the client ssh config offers for
any `iso@` login, so no password is needed. It also has the dendrix
cache configured and tailscale available (`sudo tailscale up` for
installs off the LAN). It boots with `toram`, so the USB stick can be
removed once it is up.

With the upstream NixOS ISO, set a password with `passwd` on the console
first and use `-T nixos@<installer-ip>`. aarch64 hosts use nixos-anywhere
instead, except the `mobile` Chromebooks: boot the device's
[nura-nix](https://git.samtee.uk/Cuppa/nura-nix) `minimal` installer image
from USB (its `docs/install.md` covers developer mode and USB boot), join
Wi-Fi with `nmtui` and set a password with `passwd` on its console, then run
`deploy-py -H <hostname> -T nixos@<installer-ip>`. deploy-py copies the
installer's Wi-Fi connections into the installed system, so the tablet is
back online after the reboot. The host's
`<hostname>Disko` module sets nura-nix's `nura.disk` options, which lay out
the `KERNEL-A`/`KERNEL-B` slots its bootloader writes to. With
`nura.disk.encrypt = true`, disko asks for the LUKS passphrase during the
deploy, so run deploy-py from a terminal.

Once it boots, run `sudo tailscale up` on the host, remove `"deploy"`
from its modules, then deploy the full config with `nhw` (below).

Every host with a `syncID` gets its Syncthing `cert.pem` and `key.pem`
from the `syncthing/<hostname>/cert` and `syncthing/<hostname>/key`
secrets, so its device ID survives reinstalls. Reinstalling an existing
host needs no Syncthing changes. For a new host, generate a pair with
`syncthing generate --home=<dir>` (`syncthing device-id --home=<dir>`
prints its ID for `syncID`), and add both files to `secrets.yaml` before
setting `syncID`, or the build fails sops validation. Until then, set
`syncCertVendored = false` to keep the certificate Syncthing generates
itself.

## Split the secrets per host:

Every host can decrypt all of `secrets.yaml`. To give each host only the
secrets its configuration declares, run this where the `default` age key is
available:

```sh
nix shell nixpkgs#{jq,sops} -c scripts/split-secrets.sh
git add secrets
```

A host uses `secrets/<hostname>.yaml` as soon as it exists, and
`secrets.yaml` until then. Afterwards:

1. Remove the host keys from the `secrets.yaml` rule in `.sops.yaml` and run
   `sops updatekeys secrets.yaml`, so it is only the source for the script.
2. Rotate the secrets. Git history still has the old file, which every host
   key can decrypt.

To change a secret, edit `secrets.yaml` and run the script again.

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

CI runs on `git.samtee.uk` (not GitHub, so `gh` does not work):

- `.forgejo/workflows/check.yml` runs on pull requests: builds
  `ciJobs.<system>` for `x86_64-linux` (on hp) and `aarch64-linux` (on
  oracle) in parallel, each on its native runner, without pushing to the
  cache.
- `.forgejo/workflows/cache.yml` runs on pushes to `main` and
  `testing-*`, nightly and on manual dispatch. A `prepare` job updates the
  lock file and T3 Code (nightly) and parks the commit on `ci/lock-update-<run>`.
  The same per-system `build` jobs then build it and push to the Attic
  cache. Once both pass, `release` syncs generated docs, pushes the lock
  and docs commits to the branch and releases `main` to the `deploy`
  branch.
- `.forgejo/workflows/installer.yml` runs weekly (Monday 03:00 UTC, after
  the nightly lock update) and on manual dispatch: builds the x86_64
  installer ISO and publishes it, with a `.sha256`, as an
  `installer-<date>-<sha>` release, deleting older `installer-*` releases.

`scripts/ci-logs.sh` uses `$FORGEJO_TOKEN` or the `fj auth login` token
(from `$XDG_DATA_HOME/forgejo-cli/keys.json`, falling back to
`~/Library/Application Support/forgejo-cli.forgejo-cli/keys.json` on macOS).

```sh
scripts/ci-logs.sh list [N]               # recent runs with status
scripts/ci-logs.sh <run|latest|failed>    # job logs (ANSI/timestamps stripped, --raw to keep)
```
