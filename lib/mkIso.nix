{
  lib,
  self,
  ...
}: {
  mkIso = hostname: let
    inherit (self.modules) nixos;
    inherit (self.hosts.${hostname}) username system pubKey modules;
  in {
    ${hostname} = lib.nixosSystem {
      specialArgs = {inherit hostname username;};
      modules =
        [
          nixos.installer
          {
            networking.hostName = hostname;
            nixpkgs.hostPlatform = system;
            users.users.${username}.openssh.authorizedKeys.keys = [pubKey];
          }
        ]
        ++ map (name: nixos.${name}) modules
        ++ (
          if nixos ? ${hostname}
          then [nixos.${hostname}]
          else builtins.trace "warning: host '${hostname}' defines no 'nixos.${hostname}' module, skipping" []
        );
    };
  };
}
