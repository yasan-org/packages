#!/usr/bin/env bash
# Prints "<repository> <package name> <tag>" for every app in apps.txt, where <tag> is the newest of the app's recent
# releases that carries every Linux package. Release workflows attach the packages some time after a release is
# published, so the latest release is routinely incomplete; until it is complete the previous one stays published.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RECENT=5

while read -r repo package _ <&3 || [[ -n "$repo" ]]; do
  [[ -z "$repo" || "$repo" == \#* ]] && continue
  tags="$(gh release list --repo "$repo" --exclude-drafts --exclude-pre-releases --limit "$RECENT" \
    --json tagName --jq '.[].tagName')"
  found=""
  for tag in $tags; do
    assets="$(gh release view "$tag" --repo "$repo" --json assets --jq '.assets[].name')"
    complete=1
    for arch in x86_64 arm64; do
      for extension in deb rpm flatpak; do
        grep --quiet --line-regexp --fixed-strings "$package-linux-$arch-$tag.$extension" <<<"$assets" || complete=0
      done
    done
    if [[ "$complete" == 1 ]]; then
      found="$tag"
      break
    fi
    echo "$repo $tag does not have every Linux package yet" >&2
  done
  if [[ -n "$found" ]]; then
    echo "$repo $package $found"
  else
    echo "::warning::Skipping $package: none of the last $RECENT releases of $repo has every Linux package" >&2
  fi
done 3<"$ROOT/apps.txt"
