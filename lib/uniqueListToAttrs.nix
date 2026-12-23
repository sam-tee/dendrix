{lib, ...}: let
  inherit (lib) attrNames concatStringsSep filterAttrs groupBy length listToAttrs;
in {
  uniqueListToAttrs = what: pairs: let
    duplicates =
      pairs
      |> groupBy (pair: pair.name)
      |> filterAttrs (_: group: length group > 1)
      |> attrNames;
  in
    if duplicates == []
    then listToAttrs pairs
    else throw "duplicate ${what}: ${concatStringsSep ", " duplicates}";
}
