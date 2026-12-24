_: {
  flake.wmApps = {
    browser = {
      hotkey = "b";
      workspace = 1;
      dock = true;
      darwin = {
        bundleId = "net.imput.helium";
        package = {config, ...}: config.programs.helium.package;
        app = {config, ...}: "${config.programs.helium.package}/Applications/Helium.app";
      };
      linux = {
        appId = "helium";
        desktopId = "helium.desktop";
        command = "helium --new-window --ozone-platform=wayland";
        package = {config, ...}: config.programs.helium.package;
      };
    };
    editor = {
      hotkey = "z";
      workspace = 2;
      dock = true;
      darwin = {
        bundleId = "dev.zed.Zed";
        package = {pkgs, ...}: pkgs.zed-editor;
        app = {pkgs, ...}: "${pkgs.zed-editor}/Applications/Zed.app";
      };
      linux = {
        appId = "dev.zed.Zed";
        desktopId = "dev.zed.Zed.desktop";
        mimeTypes = [
          "application/json"
          "application/toml"
          "application/x-shellscript"
          "application/xml"
          "text/markdown"
          "text/plain"
          "text/x-python"
          "text/x-script.python"
        ];
        command = "zeditor";
        package = {pkgs, ...}: pkgs.zed-editor;
      };
    };
    terminal = {
      hotkey = "enter";
      workspace = 3;
      dock = true;
      darwin = {
        bundleId = "com.mitchellh.ghostty";
        package = {pkgs, ...}: pkgs.ghostty-bin;
        app = {pkgs, ...}: "${pkgs.ghostty-bin}/Applications/Ghostty.app";
      };
      linux = {
        appId = "com.mitchellh.ghostty";
        desktopId = "com.mitchellh.ghostty.desktop";
        command = "ghostty";
        package = {pkgs, ...}: pkgs.ghostty;
      };
    };
    t3 = {
      hotkey = "t";
      workspace = 4;
      dock = true;
      darwin = {
        bundleId = "com.t3tools.t3code";
        package = {config, ...}: config.programs.t3code.finalPackage;
        app = {config, ...}: config.programs.t3code.appBundle;
      };
      linux = {
        appId = "t3code";
        desktopId = "t3code.desktop";
        command = "t3code-desktop";
        package = {config, ...}: config.programs.t3code.finalPackage;
      };
    };
    music = {
      workspace = 5;
      dock = true;
      darwin = {
        bundleId = "com.spotify.client";
        package = {pkgs, ...}: pkgs.spotify;
        app = {pkgs, ...}: "${pkgs.spotify}/Applications/Spotify.app";
      };
      linux = {
        appId = "[Ss]potify";
        desktopId = "spotify.desktop";
        command = "spotify";
        package = {pkgs, ...}: pkgs.spotify;
      };
    };
    files = {
      hotkey = "e";
      darwin.bundleId = "com.apple.finder";
      linux = {
        appId = "dev.noctalia.luciole";
        desktopId = "dev.noctalia.luciole.desktop";
        mimeTypes = ["inode/directory"];
        command = "luciole";
        package = {pkgs, ...}: pkgs.luciole;
      };
    };
  };
}
