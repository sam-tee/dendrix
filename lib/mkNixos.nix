{
  lib,
  self,
  ...
}: let
  inherit (lib) elem isDeployBundle mkDefault mkNixosModules nixosSystem optional;
in {
  isDeployBundle = hostname: elem "deploy" self.hosts.${hostname}.modules;

  mkNixosModules = hostname: let
    inherit (self.modules) generic nixos;
    inherit (self.hosts.${hostname}) username system pubKey modules hostType;
    hardwareName = "${hostname}Hardware";
    diskoName = "${hostname}Disko";
    deploying = isDeployBundle hostname;
  in
    if nixos ? ${hardwareName}
    then
      [
        {
          networking.hostName = hostname;
          nixpkgs.hostPlatform = mkDefault system;
          users.users.${username}.openssh.authorizedKeys.keys = [pubKey];
          system.stateVersion = "24.05";
        }
      ]
      ++ optional (!deploying) generic.default
      ++ optional (!deploying) nixos.default
      ++ [
        nixos.boot
        nixos.${hardwareName}
      ]
      ++ (
        if deploying
        then [nixos.deploy]
        else
          map (name: nixos.${name}) modules
          ++ (
            if nixos ? ${hostname}
            then [nixos.${hostname}]
            else builtins.trace "warning: host '${hostname}' defines no 'nixos.${hostname}' module, skipping" []
          )
      )
      ++ optional (nixos ? ${diskoName}) nixos.${diskoName}
    else throw "host '${hostname}' (hostType '${hostType}') needs a 'flake.modules.nixos.${hardwareName}' hardware module";

  mkNixos = hostname: {
    ${hostname} = nixosSystem {
      specialArgs = {
        inherit hostname;
        inherit (self.hosts.${hostname}) username;
      };
      modules = mkNixosModules hostname;
    };
  };
}
