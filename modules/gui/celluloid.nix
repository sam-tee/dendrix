{
  flake.modules.nixos.celluloid = {
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) genAttrs;
    # mpv clamps speed to 0.01 rather than stopping at the last whole step, which
    # would leave every later step misaligned, so slowing down bounces back to 0.5.
    inputConf = pkgs.writeText "celluloid-input.conf" ''
      s add speed -0.5; set speed ''${?speed==0.01:0.5}''${!speed==0.01:''${=speed}}
      d add speed 0.5
    '';
  in {
    environment.systemPackages = [pkgs.celluloid];
    programs.dconf = {
      enable = true;
      profiles.user.databases = [
        {
          settings."io/github/celluloid-player/celluloid" = {
            mpv-input-config-enable = true;
            mpv-input-config-file = "file://${inputConf}";
          };
        }
      ];
    };
    xdg.mime.defaultApplications = genAttrs [
      "video/3gpp"
      "video/mp2t"
      "video/mp4"
      "video/mpeg"
      "video/ogg"
      "video/quicktime"
      "video/webm"
      "video/x-flv"
      "video/x-m4v"
      "video/x-matroska"
      "video/x-ms-wmv"
      "video/x-msvideo"
    ] (_: "io.github.celluloid_player.Celluloid.desktop");
  };
}
