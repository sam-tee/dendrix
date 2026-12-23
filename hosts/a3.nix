{lib, ...}: let
  hostname = "a3";
  inherit (lib) mkDefault singleton;
in {
  flake = {
    hosts.${hostname} = {
      username = "sam";
      system = "x86_64-linux";
      hostType = "desktop";
      pubKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPg6t5m8Ib8Fn+tR4lxJOsi/oKXp6uRSmaX0sfNBmLkU";
      syncID = "M7NGXTT-V47I3WQ-63BVVY3-I3TDBCF-T6YZNVP-KBT5JRC-2K6G7OZ-QBWEHAT";
      tailscaleIP = "100.100.10.11";
      modules = [
        "calibre"
        "hyprland"
        # "jovian"
        "linuxAll"
        "phonecam"
        "steam"
        "sunshine"
        "umbriel"
        "vms"
      ];
    };

    modules.nixos = {
      ${hostname} = {pkgs, ...}: {
        services.gvfs.enable = true;
        users.users.sam.extraGroups = ["input"];
        environment.systemPackages = with pkgs; [
          libmtp
          gvfs
          kicad
        ];
        networking.interfaces.enp4s0.wakeOnLan.enable = true;
        hardware.graphics.extraPackages = with pkgs; [
          intel-compute-runtime
          intel-media-driver
          intel-graphics-compiler
          vpl-gpu-rt
          level-zero
        ];
        wm.outputs = ["DP-1" "DP-4"];
        programs.umbriel.settings.output = {
          DP-1 = {
            mode = "3440x1440@240";
            position = [0 1440];
          };
          DP-4 = {
            mode = "2560x1440@59.95";
            position = [440 0];
            transform = "180";
          };
        };
        hjem.extraModules = singleton {
          xdg.config.files."hypr/hyprland.lua".text = ''
            hl.monitor({output="DP-1", scale=1, mode="3440x1440@240Hz", position="0x1440"})
            hl.monitor({output="DP-4", scale=1, mode="2560x1440@59.95Hz", position="440x0", transform=2})
            -- auto-HDR modesets the AOC ultrawide on fullscreen and it goes black
            hl.config({render = {cm_auto_hdr = 0}})
          '';
        };
      };

      "${hostname}Hardware" = {
        config,
        modulesPath,
        ...
      }: {
        imports = [(modulesPath + "/installer/scan/not-detected.nix")];
        boot.initrd = {
          availableKernelModules = ["nvme" "xhci_pci" "ahci" "usb_storage" "usbhid" "sd_mod"];
          luks.devices = {
            "luksRoot".device = "/dev/disk/by-uuid/e9a7557e-5a21-4867-b89f-fcbedddc91ff";
            "luksSwap".device = "/dev/disk/by-uuid/f83d2bd7-bce7-41a9-a319-dc192f1a2d8d";
          };
        };
        boot.kernelModules = ["kvm-amd" "rtw88_8821au" "uinput"];
        fileSystems = {
          "/" = {
            device = "/dev/mapper/luksRoot";
            fsType = "ext4";
          };
          "/boot" = {
            device = "/dev/disk/by-uuid/9ECA-2C6A";
            fsType = "vfat";
            options = ["fmask=0077" "dmask=0077"];
          };
          "/home/sam/hardDrive" = {
            device = "/dev/disk/by-uuid/61410c09-7289-4d7d-aff7-b9053bb5224a";
            fsType = "ext4";
          };
          "/mnt/320" = {
            device = "/dev/disk/by-uuid/7fe30e78-6b4b-4364-aff6-bdcac4befc3d";
            fsType = "xfs";
            options = ["defaults" "nofail"];
          };
        };
        swapDevices = [{device = "/dev/mapper/luksSwap";}];
        nixpkgs.hostPlatform = mkDefault "x86_64-linux";
        hardware.cpu.amd.updateMicrocode = mkDefault config.hardware.enableRedistributableFirmware;
        hardware.enableRedistributableFirmware = true;
      };
    };
  };
}
