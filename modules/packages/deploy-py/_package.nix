{
  lib,
  stdenvNoCC,
  makeWrapper,
  python3,
  git,
  nix,
  openssh,
  sops,
  ssh-to-age,
}: let
  python = python3.withPackages (ps: [ps.ruamel-yaml]);
in
  stdenvNoCC.mkDerivation {
    pname = "deploy-py";
    version = "0.1.0";
    src = ./deploy-py.py;
    dontUnpack = true;
    nativeBuildInputs = [makeWrapper];

    installPhase = ''
      runHook preInstall
      install -Dm644 $src $out/libexec/deploy-py
      makeWrapper ${python.interpreter} $out/bin/deploy-py \
        --add-flags $out/libexec/deploy-py \
        --prefix PATH : ${lib.makeBinPath [git nix openssh sops ssh-to-age]}
      runHook postInstall
    '';

    meta = {
      description = "Bootstrap a NixOS host with nixos-anywhere and enrol its key in sops";
      mainProgram = "deploy-py";
    };
  }
