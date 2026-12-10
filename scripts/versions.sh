#!/usr/bin/env bash
# Prints "<repository> <package name> <tag>" for every app in apps.txt, where <tag> is the newest of the app's recent
# releases that carries every Linux package, and the Android package if apps.txt gives the app an Android application
# ID. Release workflows attach the packages some time after a release is published, so the latest release is routinely
# incomplete; until it is complete the previous one stays published.
# Fails when an app has no complete release at all, so that it cannot silently drop out of the repositories.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RECENT=5

while read -r repo package android _ <&3 || [[ -n "$repo" ]]; do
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
    if [[ -n "$android" ]]; then
      # Newer releases put the version code after the tag.
      grep --quiet --line-regexp --extended-regexp "$package-android-${tag//./\\.}(-[0-9]+)?\\.apk" <<<"$assets" ||
        complete=0
    fi
    if [[ "$complete" == 1 ]]; then
      found="$tag"
      break
    fi
    echo "$repo $tag does not have every package yet" >&2
  done
  if [[ -n "$found" ]]; then
    echo "$repo $package $found"
  else
    echo "::error::None of the last $RECENT releases of $repo has every package for $package" >&2
    exit 1
  fi
done 3<"$ROOT/apps.txt"
