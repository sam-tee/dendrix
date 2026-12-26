_: let
  hostname = "oracle";
in {
  flake = {
    hosts.${hostname} = {
      username = "sam";
      system = "aarch64-linux";
      hostType = "server";
      pubKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILyO7UE5sJmZcNOvsPW148NkH4tk5SefBU32Z66+KWqH";
      remoteBuilder.publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUNibHRXL0ZUai9VSTRnOHZ3VndTTFZtbmltdndkRDJzMEx0d0tRV0szTTYgcm9vdEBvcmFjbGUK";
      syncID = "D4AMT2I-LC25UJA-TONYLR3-I4NLPMP-GYBVM2O-TMTAKC6-I5FE3UE-QG7SSQ3";
      tailscaleIP = "100.100.10.20";
      publicIP = "140.238.96.183";
      forgejoRunner.uuid = "684bbd79-0b82-4d37-b628-80ed3a4b2ee4";
    };

    modules.nixos = {
      ${hostname} = {pkgs, ...}: {
        environment.systemPackages = [pkgs.ffmpeg-headless];
        # Agents get passwordless root, and this host holds Vaultwarden and Forgejo.
        programs.t3code.enable = false;
        # nura-nix's CI pushes its kernels and image systems here; the runner
        # is not a trusted user, so it cannot add the substituter itself.
        nix.settings = {
          extra-substituters = ["https://cache.samt.ee/nura"];
          extra-trusted-public-keys = ["nura:GfDSLkzVj59iWdkQPXTT6I996EBihV2HvHfCzAWveJ0="];
        };
        systemd.services.forgejo-runner-default.serviceConfig = {
          MemoryHigh = "16G";
          MemoryMax = "20G";
          ManagedOOMMemoryPressure = "kill";
          ManagedOOMSwap = "kill";
        };
      };

      "${hostname}Hardware" = {
        lib,
        modulesPath,
        ...
      }: {
        imports = [(modulesPath + "/profiles/qemu-guest.nix")];
        boot = {
          initrd.availableKernelModules = ["xhci_pci" "virtio_pci" "virtio_scsi" "usbhid"];
          kernelParams = ["net.ifnames=0"];
        };
        nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
      };

      "${hostname}Disko" = _: {
        disko.devices.disk.main = {
          type = "disk";
          device = "/dev/sda";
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
                };
              };
              root = {
                size = "100%";
                content = {
                  type = "filesystem";
                  format = "ext4";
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
