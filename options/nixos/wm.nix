{
  flake.modules.nixos.default = {lib, ...}: let
    inherit (lib) mkOption;
    inherit (lib.types) listOf str;
  in {
    options.wm.outputs = mkOption {
      type = listOf str;
      default = [];
      example = ["DP-1" "HDMI-A-1"];
      description = ''
        Connector names of the host's monitors, main one first. As with
        teacup, the main monitor holds workspaces 1 to 9 and each other one a
        workspace of its own, numbered from 10 in this order. Empty leaves
        workspace placement to the window manager.
      '';
    };
  };
}
