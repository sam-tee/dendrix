#!/usr/bin/env bash
# Split secrets.yaml into secrets/<host>.yaml, each holding only the secrets
# that host's configuration declares and readable only by that host and the
# `default` key (see .sops.yaml). Needs the `default` age key.
#
# Usage: split-secrets.sh [host...]   (default: every host that uses sops)
#
# Decrypted values only pass through pipes, never to disk or arguments.
# Re-run it after a host starts using another secret.
set -euo pipefail

for cmd in jq nix sops; do
  command -v "$cmd" >/dev/null || {
    echo "error: $cmd is required (try: nix shell nixpkgs#{jq,sops})" >&2
    exit 1
  }
done

cd "$(dirname "${BASH_SOURCE[0]}")/.."

configs() {
  nix eval --json ".#$1" --apply builtins.attrNames | jq -r --arg set "$1" '.[] | "\($set) \(.)"'
}

mkdir -p secrets
{
  configs nixosConfigurations
  configs darwinConfigurations
} | while read -r set host; do
  if [ $# -gt 0 ] && [[ " $* " != *" $host "* ]]; then
    continue
  fi
  keys=$(nix eval --json ".#$set.$host.config" \
    --apply 'c: map (s: s.key) (builtins.attrValues (c.sops.secrets or {}))')
  if [ "$(jq length <<<"$keys")" -eq 0 ]; then
    echo "$host: uses no secrets, skipped"
    continue
  fi

  target="secrets/$host.yaml"
  partial=$(mktemp "secrets/.$host.XXXXXX")
  trap 'rm -f "$partial"' EXIT
  sops decrypt --output-type json secrets.yaml \
    | jq --argjson keys "$keys" '. as $all | reduce $keys[] as $key ({};
        ($key | split("/")) as $path
        | ($all | getpath($path)) as $value
        | if $value == null then error("missing secret: \($key)") else setpath($path; $value) end)' \
    | sops encrypt --filename-override "$target" --input-type json --output-type yaml /dev/stdin >"$partial"
  mv "$partial" "$target"
  echo "$target: $(jq 'unique | length' <<<"$keys") secrets"
done
