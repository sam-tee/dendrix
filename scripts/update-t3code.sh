#!/usr/bin/env bash
# Bump a pinned T3 Code channel (modules/packages/t3code/sources-<channel>.json)
# to its latest upstream release, then verify it evaluates and builds.
#
# Usage: update-t3code.sh [--channel stable|unstable] [--check] [--force] [--repo PATH]
#
#   --channel  stable (latest release, default) or unstable (latest nightly)
#   --check    print current vs latest release without changing anything
#   --force    rewrite the sources file even when already on the latest release
#   --repo     flake checkout to update (default: "$HOME/dendrix")
#
# Hashes come from the release's SHA256SUMS (CLI tarballs) and electron-builder
# manifests (desktop apps), so nothing large is downloaded to compute them.
# The darwin assets are cross-checked by downloading them, because CI (Linux)
# can't build the darwin package to verify them.
set -euo pipefail
shopt -s inherit_errexit 2>/dev/null || {
  echo "error: bash >= 4.4 is required (macOS /bin/bash is 3.2; use nix's bash)" >&2
  exit 1
}

for cmd in curl jq nix awk; do
  command -v "$cmd" >/dev/null || {
    echo "error: $cmd is required" >&2
    exit 1
  }
done

REPO="${HOME}/dendrix"
CHANNEL=stable
CHECK=0
FORCE=0

while [ $# -gt 0 ]; do
  case "$1" in
    --check) CHECK=1; shift ;;
    --force) FORCE=1; shift ;;
    --repo) REPO="$2"; shift 2 ;;
    --channel) CHANNEL="$2"; shift 2 ;;
    -h | --help)
      sed -n '2,14p' "$0"
      exit 0
      ;;
    *)
      echo "error: unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

case "$CHANNEL" in
  stable)
    manifest_prefix=latest
    version_re='^[0-9]+\.[0-9]+\.[0-9]+$'
    ;;
  unstable)
    manifest_prefix=nightly
    version_re='^[0-9]+\.[0-9]+\.[0-9]+-nightly\.[0-9]+\.[0-9]+$'
    ;;
  *)
    echo "error: unknown channel: $CHANNEL (expected stable or unstable)" >&2
    exit 1
    ;;
esac

FILE="$REPO/modules/packages/t3code/sources-${CHANNEL}.json"
[ -f "$FILE" ] || {
  echo "error: sources file not found: $FILE (is --repo correct?)" >&2
  exit 1
}

current="$(jq -r '.version' "$FILE")"
if [ "$CHANNEL" = stable ]; then
  # releases/latest only ever returns a published, non-prerelease release.
  release="$(curl -fsSL "https://api.github.com/repos/pingdotgg/t3code/releases/latest")"
else
  release="$(curl -fsSL "https://api.github.com/repos/pingdotgg/t3code/releases?per_page=30" | jq -c '[.[] | select(.prerelease and (.tag_name | contains("nightly")))] | first // empty')"
  [ -n "$release" ] || {
    echo "error: no nightly release found via GitHub API" >&2
    exit 1
  }
fi
tag="$(jq -r '.tag_name' <<<"$release")"
latest="${tag#v}"
if [[ ! "$latest" =~ $version_re ]]; then
  echo "error: unexpected $CHANNEL release tag: $tag" >&2
  exit 1
fi

echo "current: $current"
echo "latest:  $latest"

if [ "$current" = "$latest" ] && [ "$FORCE" -eq 0 ]; then
  echo "already on the latest release"
  exit 0
fi

if [ "$CHECK" -eq 1 ]; then
  echo "update available (dry run, no changes made)"
  exit 0
fi

base="https://github.com/pingdotgg/t3code/releases/download/${tag}"
fetch_text() { curl -fsSL "$base/$1"; }

sums="$(fetch_text SHA256SUMS)"
manifest_linux_x64="$(fetch_text "${manifest_prefix}-linux.yml")"
manifest_linux_arm64="$(fetch_text "${manifest_prefix}-linux-arm64.yml")"
manifest_mac="$(fetch_text "${manifest_prefix}-mac.yml")"

check_name() {
  local name="$1"
  if [[ ! "$name" =~ ^[A-Za-z0-9._-]+$ ]] || ! jq -e --arg n "$name" 'any(.assets[]; .name == $n)' <<<"$release" >/dev/null; then
    echo "error: release $tag has no asset named '$name'" >&2
    return 1
  fi
}

cli_asset() {
  local name="t3-${latest}-$1.tar.gz" hex
  check_name "$name"
  hex="$(awk -v f="$name" '$2 == f { print $1 }' <<<"$sums")"
  if [[ ! "$hex" =~ ^[0-9a-f]{64}$ ]]; then
    echo "error: no SHA256SUMS entry for $name" >&2
    return 1
  fi
  jq -n --arg name "$name" --arg hash "$(nix hash convert --hash-algo sha256 --to sri "$hex")" '{$name, $hash}'
}

# electron-builder manifests list every desktop artefact as `- url: NAME`
# followed by `sha512: BASE64`.
desktop_asset() {
  local manifest="$1" pattern="$2" name sha
  name="$(awk -v re="$pattern" '$1 == "-" && $2 == "url:" && $3 ~ re { print $3 }' <<<"$manifest")"
  if [ "$(wc -l <<<"$name")" -ne 1 ] || [ -z "$name" ]; then
    echo "error: expected exactly one desktop asset matching $pattern in $tag" >&2
    return 1
  fi
  check_name "$name"
  sha="$(awk -v f="$name" '$1 == "-" && $2 == "url:" { cur = $3 } $1 == "sha512:" && cur == f { print $2; exit }' <<<"$manifest")"
  if [[ ! "$sha" =~ ^[A-Za-z0-9+/]{86}==$ ]]; then
    echo "error: no sha512 for $name in its manifest" >&2
    return 1
  fi
  jq -n --arg name "$name" --arg hash "sha512-$sha" '{$name, $hash}'
}

verify_download() {
  local asset="$1" name hash algo got
  name="$(jq -r '.name' <<<"$asset")"
  hash="$(jq -r '.hash' <<<"$asset")"
  algo="${hash%%-*}"
  echo "verifying $name ..." >&2
  got="$(nix store prefetch-file --json --hash-type "$algo" "$base/$name" | jq -r '.hash')"
  if [ "$got" != "$hash" ]; then
    echo "error: $name hashes to $got, upstream published $hash" >&2
    return 1
  fi
}

x64_cli="$(cli_asset linux-x64)"
arm64_cli="$(cli_asset linux-arm64)"
darwin_cli="$(cli_asset darwin-arm64)"
x64_desktop="$(desktop_asset "$manifest_linux_x64" '\.AppImage$')"
arm64_desktop="$(desktop_asset "$manifest_linux_arm64" '\.AppImage$')"
darwin_desktop="$(desktop_asset "$manifest_mac" '-arm64\.zip$')"

verify_download "$darwin_cli"
verify_download "$darwin_desktop"

backup="$(mktemp)"
cp "$FILE" "$backup"
rollback() {
  echo "update failed, restoring $FILE to its previous version ..." >&2
  cp "$backup" "$FILE"
  rm -f "$backup"
  exit 1
}

tmp="$(mktemp "$(dirname "$FILE")/.sources.XXXXXX")"
jq -n \
  --arg version "$latest" \
  --argjson x64_cli "$x64_cli" --argjson x64_desktop "$x64_desktop" \
  --argjson arm64_cli "$arm64_cli" --argjson arm64_desktop "$arm64_desktop" \
  --argjson darwin_cli "$darwin_cli" --argjson darwin_desktop "$darwin_desktop" \
  '{
    $version,
    assets: {
      "x86_64-linux": {cli: $x64_cli, desktop: $x64_desktop},
      "aarch64-linux": {cli: $arm64_cli, desktop: $arm64_desktop},
      "aarch64-darwin": {cli: $darwin_cli, desktop: $darwin_desktop}
    }
  }' >"$tmp" || {
  rm -f "$tmp"
  rollback
}
mv "$tmp" "$FILE"
echo "bumped $FILE to $latest"

echo "verifying evaluation ..."
for system in x86_64-linux aarch64-linux aarch64-darwin; do
  nix eval "$REPO#packages.$system.t3code-${CHANNEL}.outPath" >/dev/null || rollback
done
echo "verifying build ..."
nix build --no-link "$REPO#t3code-${CHANNEL}" || rollback
rm -f "$backup"
echo "build verified"
