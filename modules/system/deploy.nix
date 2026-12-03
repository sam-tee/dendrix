{
  inputs,
  self,
  ...
}: {
  flake.modules.nixos.deploy = {lib, ...}: {
    imports = [
      inputs.disko.nixosModules.disko
      self.modules.generic.nixSettings
      self.modules.nixos.fleetFirmware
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
  };
}
