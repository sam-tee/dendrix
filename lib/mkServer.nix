{
  lib,
  self,
  ...
}: let
  inherit (lib) isDeployBundle mkNixosModules nixosSystem optional;
in {
  mkServer = hostname: {
    ${hostname} = nixosSystem {
      specialArgs = {
        inherit hostname;
        inherit (self.hosts.${hostname}) username;
      };
      modules = optional (!isDeployBundle hostname) self.modules.nixos.server ++ mkNixosModules hostname;
    };
  };
}
