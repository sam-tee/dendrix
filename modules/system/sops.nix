{
  inputs,
  self,
  ...
}: {
  flake.modules =
    ["darwin" "nixos"]
    |> map (type: {
      name = type;
      value = {
        default = self.modules.${type}.sops;
        sops = {hostname, ...}: let
          hostFile = "${self}/secrets/${hostname}.yaml";
        in {
          imports = [inputs.sops-nix."${type}Modules".sops];
          sops = {
            # Falls back until scripts/split-secrets.sh has been run.
            defaultSopsFile =
              if builtins.pathExists hostFile
              then hostFile
              else "${self}/secrets.yaml";
            gnupg.sshKeyPaths = [];
          };
        };
      };
    })
    |> builtins.listToAttrs;
}
