{
  lib,
  stdenvNoCC,
  makeWrapper,
  bash,
  chromium,
  imagemagick,
  openbox,
  openssl,
  python3,
  systemd,
  tigervnc,
  xdotool,
  xdpyinfo,
  xmodmap,
  xprop,
  xwininfo,
}: let
  inherit (lib) getLib licenses makeBinPath platforms;
in
  stdenvNoCC.mkDerivation {
    pname = "agent-screens";
    version = "0-t3os-0.0.6";
    src = ./.;

    nativeBuildInputs = [makeWrapper];
    buildInputs = [python3];
    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall

      install -Dm644 -t $out/libexec/agent-screens daemon.py mcp.py
      install -Dm644 -t $out/share/agent-screens shell-hook.sh LICENSE
      substituteInPlace $out/libexec/agent-screens/daemon.py \
        --replace-fail '"libcrypto.so.3"' '"${getLib openssl}/lib/libcrypto.so.3"'

      install -Dm644 ${openbox}/etc/xdg/openbox/rc.xml $out/share/agent-screens/openbox.xml
      substituteInPlace $out/share/agent-screens/openbox.xml \
        --replace-fail '<number>4</number>' '<number>1</number>' \
        --replace-fail '<titleLayout>NLIMC</titleLayout>' '<titleLayout>LMC</titleLayout>'

      makeWrapper ${python3}/bin/python3 $out/bin/agent-screens \
        --add-flags $out/libexec/agent-screens/daemon.py \
        --set AGENT_SCREENS_OPENBOX_CONFIG $out/share/agent-screens/openbox.xml \
        --prefix PATH : ${makeBinPath [bash chromium openbox systemd tigervnc]}
      makeWrapper ${python3}/bin/python3 $out/bin/agent-screens-mcp \
        --add-flags $out/libexec/agent-screens/mcp.py \
        --prefix PATH : ${makeBinPath [imagemagick xdotool xdpyinfo xmodmap xprop xwininfo]}

      runHook postInstall
    '';

    meta = {
      description = "Private X screen for each coding agent session, with an MCP server to look, click and type";
      license = licenses.mit;
      platforms = platforms.linux;
      mainProgram = "agent-screens";
    };
  }
