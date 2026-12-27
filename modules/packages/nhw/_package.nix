{
  lib,
  stdenvNoCC,
  makeWrapper,
  git,
  python3,
  nh,
  nix,
  openssh,
  rsync,
}:
stdenvNoCC.mkDerivation {
  pname = "nhw";
  version = "0.1.0";
  src = ./nhw.py;
  dontUnpack = true;
  nativeBuildInputs = [makeWrapper];

  installPhase = ''
    runHook preInstall
    install -Dm644 $src $out/libexec/nhw
    makeWrapper ${python3.interpreter} $out/bin/nhw \
      --add-flags $out/libexec/nhw \
      --prefix PATH : ${lib.makeBinPath [git nh nix openssh rsync]}
    runHook postInstall
  '';

  meta = {
    description = "Wrapper around nh for deploying NixOS and nix-darwin hosts from a flake";
    mainProgram = "nhw";
  };
}
