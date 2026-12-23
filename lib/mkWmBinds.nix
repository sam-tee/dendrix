{
  lib,
  self,
  ...
}: let
  inherit (lib) concatLists concatStringsSep head isFunction mapAttrsToList nameValuePair optional splitString tail;
in {
  mkWmBinds = {
    wm,
    commands,
    partial ? false,
  }:
    self.wmKeys
    |> mapAttrsToList (key: action: let
      words = splitString " " action;
      name = head words;
      command = commands.${name};
    in
      if commands ? ${name}
      then [
        (nameValuePair key (
          if isFunction command
          then command (concatStringsSep " " (tail words))
          else command
        ))
      ]
      else optional (!partial) (throw "${wm} has no command for wmKeys action '${name}'"))
    |> concatLists;
}
