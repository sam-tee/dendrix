_: {
  flake.modules.nixos.mobile = {
    zramSwap = {
      enable = true;
      memoryPercent = 100;
      memoryMax = 4 * 1024 * 1024 * 1024;
    };
  };
}
