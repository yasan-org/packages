#!/usr/bin/env bash
# Moves a Scoop manifest to a new version: sets the version, the download address and the checksum of the download.
# Usage: scripts/update-scoop.sh <package> <version>
set -euo pipefail

if [[ $# -ne 2 ]]; then
  sed -n -E '/^# Usage/s/^# //p' "${BASH_SOURCE[0]}" >&2
  exit 1
fi

package="$1"
version="$2"
manifest="bucket/$package.json"

# The address of the new download is the current one with the old version replaced.
current="$(jq -r '.version' "$manifest")"
url="$(jq -r --arg current "$current" --arg version "$version" \
  '.architecture."64bit".url | split($current) | join($version)' "$manifest")"

download="$(mktemp)"
echo "Downloading $url"
curl -fsSL --output "$download" "$url"
hash="$(sha256sum "$download" | cut -d' ' -f1)"
rm "$download"

updated="$(jq --indent 4 --arg version "$version" --arg url "$url" --arg hash "$hash" \
  '.version = $version | .architecture."64bit".url = $url | .architecture."64bit".hash = $hash' "$manifest")"
echo "$updated" >"$manifest"
echo "$package is now $version"
