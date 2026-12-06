#!/usr/bin/env bash
# Commits what changed for each app as one commit per app: its part of packages.lock, its cask and its Scoop manifest.
#
# Usage: SKIP="<package> ..." scripts/commit-updates.sh <incoming directory>
#
# The incoming directory holds versions.txt, packages.lock and, when those jobs ran, Casks/<package>.rb and
# bucket/<package>.json. Packages named in SKIP are left untouched. Run it in the repository; it does not push.
set -euo pipefail

INCOMING="$(cd "${1:?usage: commit-updates.sh <incoming directory>}" && pwd)"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

LOCK="packages.lock"

# The version a cask or a Scoop manifest names, or nothing if the file does not exist.
version_of() {
  local file="$1"
  [[ -f "$file" ]] || return 0
  case "$file" in
    *.rb) awk '$1 == "version" { gsub(/"/, "", $2); print $2; exit }' "$file" ;;
    *.json) jq --raw-output '.version' "$file" ;;
  esac
}

# What a lock file records for a package, or null.
locked() {
  local file="$1" package="$2"
  if [[ -f "$file" ]]; then
    jq --compact-output --arg package "$package" '.packages[$package]' "$file"
  else
    echo null
  fi
}

while read -r repo package version <&3; do
  if [[ " ${SKIP:-} " == *" $package "* ]]; then
    echo "::warning::$package is left for the next run, because a job that worked on it failed"
    continue
  fi

  changed_version=false

  old="$(locked "$LOCK" "$package")"
  new="$(locked "$INCOMING/$LOCK" "$package")"
  if [[ "$new" == null ]]; then
    echo "::error::The published $LOCK does not record $package"
    exit 1
  fi
  if [[ "$(jq --raw-output '.version' <<<"$new")" != "$version" ]]; then
    echo "::error::The published $LOCK records $package $(jq --raw-output '.version' <<<"$new"), not $version"
    exit 1
  fi
  if [[ "$old" != null ]]; then
    if [[ "$(jq --raw-output '.version' <<<"$old")" != "$version" ]]; then
      changed_version=true
    else
      # A file that is already published must keep its checksum.
      altered="$(jq --null-input --raw-output --argjson old "$old" --argjson new "$new" '
        def checksums:
          [.. | objects | select(has("file") or has("ref")) | { key: (.file // .ref), value: (.sha256 // .commit) }]
          | from_entries;
        ($new | checksums) as $now
        | [$old | checksums | to_entries[] | select($now[.key] != null and $now[.key] != .value) | .key]
        | join(" ")')"
      if [[ -n "$altered" ]]; then
        echo "::error::Published files of $package $version changed without a new version: $altered"
        exit 1
      fi
    fi
  fi
  [[ -f "$LOCK" ]] || echo '{}' >"$LOCK"
  jq --arg package "$package" --argjson new "$new" --slurpfile incoming "$INCOMING/$LOCK" \
    '{ note: $incoming[0].note, packages: ((.packages // {}) + { ($package): $new }) }' "$LOCK" >"$INCOMING/lock.new"
  mv "$INCOMING/lock.new" "$LOCK"
  git add "$LOCK"

  for file in "Casks/$package.rb" "bucket/$package.json"; do
    [[ -f "$INCOMING/$file" ]] || continue
    current="$(version_of "$file")"
    incoming="$(version_of "$INCOMING/$file")"
    if [[ "$incoming" != "$version" ]]; then
      echo "::error::$file is for $incoming, but $package is at $version"
      exit 1
    fi
    if [[ -n "$current" && "$current" != "$incoming" ]]; then
      changed_version=true
    fi
    mkdir -p "$(dirname "$file")"
    cp "$INCOMING/$file" "$file"
    git add "$file"
  done

  staged="$(git diff --cached --name-only)"
  if [[ -z "$staged" ]]; then
    echo "$package $version: nothing to commit"
    continue
  fi

  if [[ "$changed_version" == true ]]; then
    title="Update $package to $version"
  else
    title="Record what is published of $package $version"
  fi
  {
    echo "$title"
    echo
    echo "Release: https://github.com/$repo/releases/tag/$version"
    echo
    if grep --quiet --line-regexp "Casks/$package.rb" <<<"$staged"; then
      echo "Homebrew: Casks/$package.rb"
    fi
    if grep --quiet --line-regexp "bucket/$package.json" <<<"$staged"; then
      echo "Scoop: bucket/$package.json"
    fi
    if grep --quiet --line-regexp "$LOCK" <<<"$staged"; then
      echo "On packages.yasan.glass ($LOCK):"
      jq --raw-output '
        to_entries[] | select(.value | type == "object") | .key as $manager
        | .value | to_entries[] | "  \($manager) \(.key): \(.value.sha256 // .value.commit)"' <<<"$new"
    fi
  } >"$INCOMING/message"
  git commit --quiet --file "$INCOMING/message"
  echo "Committed: $title"
done 3<"$INCOMING/versions.txt"
