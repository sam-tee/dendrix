# nhw

A wrapper around [nh](https://github.com/nix-community/nh) that maps a
hostname to the right `nixosConfigurations` / `darwinConfigurations` output
of a flake and runs `nh os|darwin <mode>` for it, locally or against a
remote host.

```
usage: nhw [-h] [--flake FLAKE] [--host HOST] [--target TARGET] [--remote]
           [--update [UPDATE]] [--version]
           [{switch,boot,build,clean}]
```

- `--host/-H` picks the configuration (defaults to the local hostname);
  `--target/-T` overrides the SSH destination.
- `--remote/-R` builds on the target. NixOS uses nh's `--target-host` /
  `--build-host`; nix-darwin rsyncs the flake (including dirty state) to a
  temp dir on the Mac and rebuilds there over SSH. The Mac needs `nhw`
  (preferred, run locally there) or `nh` on its non-interactive SSH `PATH`.
- `--flake/-F` defaults to `$NH_FLAKE`. SSH options are read from
  `NHW_SSHOPTS`, falling back to `NH_SSHOPTS` / `NIX_SSHOPTS`.

## Nix

```sh
nix run git+https://git.samtee.party/sam-tee/nhw.git -- --help
```

The flake exposes `packages.<system>.default` and `overlays.default`.
