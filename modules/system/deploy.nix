{
  inputs,
  self,
  ...
}: {
  flake.modules.nixos.deploy = {
    lib,
    pkgs,
    ...
  }: {
    imports = [
      inputs.disko.nixosModules.disko
      self.modules.generic.nixSettings
      self.modules.nixos.networking
      self.modules.nixos.sops
      self.modules.nixos.ssh
      self.modules.nixos.system
      self.modules.nixos.tailscale
      self.modules.nixos.user
    ];
    # nixos.user sets zsh as the login shell, which NixOS refuses unless zsh is enabled; the full config gets this from the cli modules.
    programs.zsh.enable = true;
    # The first nhw deploy has to sudo non-interactively, before the sops password is known to work.
    security.sudo.wheelNeedsPassword = false;
    boot = {
      plymouth.enable = lib.mkForce false;
      binfmt.emulatedSystems = lib.mkForce [];
    };
    environment.defaultPackages = [];
    nixpkgs.flake = {
      setFlakeRegistry = false;
      setNixPath = false;
    };
    system.disableInstallerTools = true;
    hardware = {
      enableRedistributableFirmware = lib.mkForce false;
      wirelessRegulatoryDatabase = true;
      firmware = [
        (pkgs.runCommand "deploy-firmware" {} ''
          cd ${pkgs.linux-firmware}/lib/firmware
          for f in rtw88/rtw8821c* rtw88/rtw8821a* iwlwifi-ty-a0-gf-a0* xe/bmg_* i915/bmg_dmc* i915/tgl_dmc* amdgpu/picasso_* amdgpu/raven_dmcu*; do
            install -Dm444 "$(readlink -f "$f")" "$out/lib/firmware/$f"
          done
        '')
      ];
    };
  };
}
