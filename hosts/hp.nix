_: let
  hostname = "hp";
in {
  flake = {
    hosts.${hostname} = {
      username = "sam";
      system = "x86_64-linux";
      hostType = "server";
      pubKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIADGGLpndCsctBNb2X8bpEHYHFpL3ew9RI5r18FhK8tc";
      remoteBuilder = {
        publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSVBiY2QzK3dIMHkrYk01UE5qRUJnWlBrVDVkbFdKcGQ1V2txamUwdUZlYmkgcm9vdEBuaXhvcwo=";
        speedFactor = 2;
      };
      syncID = "R4MI7CD-2DXRPZF-PEP2ELA-55OVRF2-BAXPT7E-B3RA6ET-NRXTOPV-DFNUEQA";
      tailscaleIP = "100.100.10.16";
      forgejoRunner.uuid = "3c39f212-4caa-485a-8dfc-c63abe251f13";
      modules = ["hang-recovery" "laptop-server"];
    };

    modules.nixos = {
      ${hostname} = {pkgs, ...}: {
        environment.systemPackages = with pkgs; [
          ffmpeg-headless
          uv
        ];
        hardware.graphics = {
          enable = true;
          extraPackages = with pkgs; [
            intel-media-driver
            intel-ocl
          ];
        };
        systemd.tmpfiles.rules = [
          "d /mnt/data 0755 media media -"
        ];
        boot.kernelParams = ["consoleblank=60"];
        systemd.services.forgejo-runner-default.serviceConfig = {
          MemoryHigh = "16G";
          MemoryMax = "20G";
          ManagedOOMMemoryPressure = "kill";
          ManagedOOMSwap = "kill";
        };
      };

      "${hostname}Hardware" = {
        config,
        lib,
        modulesPath,
        ...
      }: {
        imports = [(modulesPath + "/installer/scan/not-detected.nix")];
        boot = {
          initrd.availableKernelModules = ["xhci_pci" "vmd" "nvme" "usb_storage" "sd_mod" "rtsx_pci_sdmmc"];
          kernelModules = ["kvm-intel"];
        };
        nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
        hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
      };

      "${hostname}Disko" = _: {
        disko.devices.disk.main = {
          type = "disk";
          device = "/dev/nvme0n1";
          content = {
            type = "gpt";
            partitions = {
              ESP = {
                size = "1G";
                type = "EF00";
                content = {
                  type = "filesystem";
                  format = "vfat";
                  mountpoint = "/boot";
                  mountOptions = ["umask=0077"];
                };
              };
              root = {
                size = "100%";
                content = {
                  type = "filesystem";
                  format = "xfs";
                  mountpoint = "/";
                };
              };
            };
          };
        };
      };
    };
  };
}
