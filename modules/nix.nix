{
  inputs,
  lib,
  self,
  ...
}: let
  inherit (lib) attrNames filterAttrs isType mkForce mkRemoteBuilder;
  flakeInputs = filterAttrs (name: value: (isType "flake" value) && (name != "self")) inputs;
  isRemoteBuilder = host: (host.remoteBuilder.publicHostKey or null) != null;
  remoteBuilders = currentHostname: let
    current = self.hosts.${currentHostname};
  in
    self.hosts
    |> filterAttrs (hostname: _: hostname != currentHostname)
    |> filterAttrs (_: isRemoteBuilder)
    # Builders forwarding same-system jobs to each other loop (hp -> u410 ->
    # hp) and deadlock, so a builder builds its own system locally.
    |> filterAttrs (_: host: !(isRemoteBuilder current && host.system == current.system))
    |> attrNames;
in {
  flake.modules = {
    generic = {
      default = self.modules.generic.nix;
      nix = {
        config,
        hostname,
        ...
      }: {
        imports = [self.modules.generic.nixSettings];
        sshPrivateKeys = remoteBuilders hostname;
        nix = {
          distributedBuilds = true;
          buildMachines = map (builder: mkRemoteBuilder config {hostname = builder;}) (remoteBuilders hostname);
          optimise.automatic = true;
          registry =
            (flakeInputs |> builtins.mapAttrs (_: flake: {inherit flake;}))
            // {
              nixpkgs = mkForce {flake = inputs.nixpkgs;};
              den.flake = self;
            };
        };
      };

      nixSettings = {
        nix = {
          channel.enable = false;
          settings = {
            use-xdg-base-directories = true;
            keep-going = true;
            warn-dirty = false;
            builders-use-substitutes = true;
            extra-substituters = ["https://${self.services.atticd.fqdn}/dendrix"];
            extra-trusted-public-keys = ["dendrix:lYCtmFj4pkP8VyJq0LryToQfVAXpMcRou8wPFKOw2xI="];
            narinfo-cache-positive-ttl = 3 * 24 * 60 * 60;
            flake-registry = "";
            experimental-features = [
              "flakes"
              "nix-command"
              "pipe-operators"
            ];
            trusted-users = [
              "root"
              "@build"
              "@wheel"
              "@admin"
            ];
          };
        };
        nixpkgs.config = {
          allowUnfree = true;
          allowUnsupportedSystem = false;
          allowAliases = false;
        };
      };
    };

    nixos.default = self.modules.nixos.nix;
    nixos.nix = {pkgs, ...}: {
      nix.settings = {
        use-cgroups = true;
        auto-allocate-uids = true;
        experimental-features = ["cgroups" "auto-allocate-uids"];
      };
      nix.optimise.dates = ["Sun 06:00"];
      systemd.timers.nh-clean.timerConfig.RandomizedDelaySec = "30min";
      programs = {
        nh = {
          enable = true;
          flake = "$HOME/dendrix";
          clean = {
            enable = true;
            dates = "*-*-* 05:00:00";
            extraArgs = "--keep-since 1d";
          };
        };
        nix-ld = {
          enable = true;
          libraries = with pkgs; [
            stdenv.cc.cc.lib
            zlib
            alsa-lib
            at-spi2-core
            cairo
            cups
            dbus
            expat
            glib
            libdrm
            libgbm
            libx11
            libxcb
            libxcomposite
            libxdamage
            libxext
            libxfixes
            libxkbcommon
            libxrandr
            nspr
            nss
            pango
          ];
        };
      };
    };
  };
}
