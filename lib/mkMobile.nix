{
  inputs,
  lib,
  self,
  ...
}: let
  inherit (lib) isDeployBundle nixosSystem optional;
in {
  mkMobile = hostname: let
    inherit (self.modules) generic nixos;
    inherit (self.hosts.${hostname}) username system pubKey modules;
    diskoName = "${hostname}Disko";
  in {
    ${hostname} = nixosSystem {
      specialArgs = {inherit hostname username;};
      modules =
        [
          nixos.mobile
          inputs.nura-nix.nixosModules.${system}
          inputs.nura-nix.nixosModules.disko
          {
            networking.hostName = hostname;
            users.users.${username}.openssh.authorizedKeys.keys = [pubKey];
            system.stateVersion = "24.05";
          }
        ]
        ++ (
          if isDeployBundle hostname
          then [nixos.deploy]
          else
            [generic.default nixos.default]
            ++ map (name: nixos.${name}) modules
            ++ (
              if nixos ? ${hostname}
              then [nixos.${hostname}]
              else builtins.trace "warning: host '${hostname}' defines no 'nixos.${hostname}' module, skipping" []
            )
        )
        ++ optional (nixos ? ${diskoName}) nixos.${diskoName};
    };
  };
}
