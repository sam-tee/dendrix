# nhw

A wrapper around [nh](https://github.com/nix-community/nh) that maps a
hostname to the right `nixosConfigurations` / `darwinConfigurations` output
of a flake and runs `nh os|darwin <mode>` for it, locally or against a
remote host.

```
usage: nhw [-h] [--flake FLAKE] [--host HOST] [--target TARGET] [--remote]
           [--update [UPDATE]] [--pr NUMBER] [--pr-remote REMOTE] [--version]
           [{switch,boot,test,build,clean}]
```

- `--host/-H` picks the configuration (defaults to the local hostname);
  `--target/-T` overrides the SSH destination.
- `--remote/-R` builds on the target. NixOS uses nh's `--target-host` /
  `--build-host`; nix-darwin rsyncs the flake (including dirty state) to a
  temp dir on the Mac and rebuilds there over SSH. The Mac needs `nhw`
  (preferred, run locally there) or `nh` on its non-interactive SSH `PATH`.
- `--pr/-P NUMBER` deploys a pull request: the flake's repo is cloned to a
  temp dir, `refs/pull/NUMBER/head` is fetched from `--pr-remote` (default
  `origin`) and checked out, and the deploy runs from there. Your own
  checkout is never touched. The mode defaults to `test` (activate without
  adding a boot entry), so a reboot gets you back; pass a mode to override.
  `nh darwin`/`nh home` have no `test`, so those default to `switch`. All
  other options combine with it as usual.
- `--flake/-F` defaults to `$NH_FLAKE`. SSH options are read from
  `NHW_SSHOPTS`, falling back to `NH_SSHOPTS` / `NIX_SSHOPTS`.
- `clean` runs `nh clean all` by default. Extra arguments after `clean`
  are forwarded to `nh clean`: if the first one is a known `nh clean`
  subcommand (`all`, `user`, `profile`, `help`) the arguments are passed
  verbatim, otherwise the default `all` is inserted first. So
  `nhw clean --keep-since 1d` runs `nh clean all --keep-since 1d`, and
  `nhw clean user --keep 5` runs `nh clean user --keep 5`.

## Nix

```sh
nix run git+https://git.samtee.party/sam-tee/nhw.git -- --help
```

The flake exposes `packages.<system>.default` and `overlays.default`.
