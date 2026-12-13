#!/usr/bin/env bash
set -euo pipefail

command -v nix >/dev/null || { echo "error: nix is required by scripts/update-services-docs.sh" >&2; exit 1; }

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$repo/docs"
doc="$repo/docs/services.md"
rows="$(mktemp)"
table="$(mktemp)"
trap 'rm -f "$rows" "$table"' EXIT

# Rows come from evaluated flake data, so any formatting of
# vars/homelab.nix works. Note nix only sees git-tracked files, so
# stage new files with `git add` before running this.
nix eval --raw "$repo#services" --apply '
  s: builtins.concatStringsSep "\n" (builtins.concatMap (n: let
    v = s.${n};
  in [
    "${n}|${if v.host == "" then "-" else v.host}|${if v.port == 0 then "-" else toString v.port}|${if v.subdomain == "" then "-" else v.subdomain}|${v.zone}"
  ]) (builtins.sort builtins.lessThan (builtins.attrNames s)))
' > "$rows"

zones="$(nix eval --raw "$repo#domains" --apply '
  d: builtins.concatStringsSep "\n" (map (z: "- `${z}`: `${d.${z}}`") (builtins.attrNames d))
')"

# Render the centered markdown table.
awk -F'|' -v hdr="Service|Machine|Port|Subdomain|Zone" '
  BEGIN {
    n = split(hdr, header, "|")
    for (i = 1; i <= n; i++) width[i] = length(header[i])
  }
  function center(s, w,   left, right) {
    left = int((w - length(s)) / 2)
    right = w - length(s) - left
    return sprintf("%*s%s%*s", left, "", s, right, "")
  }
  function dashes(n,   s) {
    s = ""
    while (n-- > 0) s = s "-"
    return s
  }
  {
    count++
    for (i = 1; i <= n; i++) {
      cell[count,i] = $i
      if (length($i) > width[i]) width[i] = length($i)
    }
  }
  END {
    for (i = 1; i <= n; i++) width[i] += 2
    printf "|"
    for (i = 1; i <= n; i++) printf " %s |", center(header[i], width[i])
    printf "\n|"
    for (i = 1; i <= n; i++) printf " %s |", center(":" dashes(width[i]-2) ":", width[i])
    printf "\n"
    for (r = 1; r <= count; r++) {
      printf "|"
      for (i = 1; i <= n; i++) printf " %s |", center(cell[r,i], width[i])
      printf "\n"
    }
  }
' "$rows" > "$table"

# Canonical copy under docs/; README.md and AGENTS.md link here.
{
  printf '# Services\n\nAuto-generated mirror — do not edit by hand. Source of truth: `flake.services` in `vars/homelab.nix` (via `scripts/update-services-docs.sh`).\n\n'
  printf 'Zones (from `flake.domains`); Caddy aborts non-tailnet requests for `private` names, except the old Forgejo name, which redirects:\n\n%s\n\n' "$zones"
  cat "$table"
} > "$doc"

if git -C "$repo" diff --quiet -- docs/; then
  echo "Services docs are up to date"
else
  echo "Services docs updated"
fi
