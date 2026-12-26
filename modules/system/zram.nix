{
  flake.modules.nixos.server = {
    config,
    lib,
    ...
  }: let
    inherit (lib) mkDefault;
  in {
    zramSwap = {
      enable = mkDefault (config.swapDevices == []);
      memoryPercent = mkDefault 25;
    };
  };
}
