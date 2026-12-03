{self, ...}: {
  flake.modules.nixos.installer = {
    lib,
    modulesPath,
    pkgs,
    username,
    ...
  }: let
    inherit (lib) mkForce removeSuffix;
    isoName = "dendrix-${builtins.substring 0 8 self.lastModifiedDate}-${removeSuffix "_64" pkgs.stdenv.hostPlatform.parsed.cpu.name}";
  in {
    imports = [
      (modulesPath + "/installer/cd-dvd/installation-cd-minimal-new-kernel-no-zfs.nix")
      self.modules.generic.nixSettings
      self.modules.nixos.fleetFirmware
    ];

    image.baseName = mkForce isoName;
    isoImage = {
      volumeID = mkForce isoName;
      edition = "dendrix";
    };

    # Installs are driven by deploy-py from another machine, which builds the
    # system there, so the image only needs what nixos-anywhere calls on the
    # target. The installer profile forces the trimmed options on, hence mkForce.
    boot = {
      swraid.enable = mkForce false;
      supportedFilesystems.cifs = mkForce false;
    };
    documentation = {
      enable = mkForce false;
      doc.enable = mkForce false;
      info.enable = mkForce false;
      man.enable = mkForce false;
      nixos.enable = mkForce false;
    };
    environment.defaultPackages = mkForce [];
    nixpkgs.flake = {
      setFlakeRegistry = false;
      setNixPath = false;
    };
    programs.git.package = pkgs.gitMinimal;
    system = {
      extraDependencies = mkForce [];
      installer.channel.enable = false;
      disableInstallerTools = true;
      tools = {
        nixos-enter.enable = true;
        nixos-install.enable = true;
      };
    };

    users.users = {
      nixos.enable = false;
      ${username} = {
        isNormalUser = true;
        extraGroups = ["wheel" "networkmanager" "video"];
        initialHashedPassword = "";
      };
    };

    services = {
      getty = {
        autologinUser = mkForce username;
        helpLine = mkForce ''
          Install from another machine with
          `deploy-py -H <hostname> -T ${username}@<this machine's ip>`.

          To set up a wireless connection, run `nmtui`.
        '';
      };
      openssh.settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        # nixos-anywhere copies its throwaway key from the login user to root
        # and reconnects as root@, so root needs key login.
        PermitRootLogin = mkForce "prohibit-password";
      };
    };
  };
}
