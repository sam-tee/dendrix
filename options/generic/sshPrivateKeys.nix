{
  flake.modules.generic.default = {lib, ...}: let
    inherit (lib) mkOption unique;
    inherit (lib.types) listOf str;
  in {
    options.sshPrivateKeys = mkOption {
      type = listOf str;
      default = [];
      apply = unique;
      description = ''
        Names from `flake.hosts` whose private key (the `ssh/<name>` secret)
        this host gets, so it can log in there. Modules that connect to
        another host add its name themselves.
      '';
    };
  };
}
