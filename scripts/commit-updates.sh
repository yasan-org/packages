#!/usr/bin/env bash
# Commits what changed for each app as one commit per app: its lock file, its cask and its Scoop manifest.
#
# Usage: SKIP="<package> ..." scripts/commit-updates.sh <incoming directory>
#
# The incoming directory holds versions.txt, lock/<package>.lock and, when those jobs ran, Casks/<package>.rb and
# bucket/<package>.json. Packages named in SKIP are left untouched. Run it in the repository; it does not push.
set -euo pipefail

INCOMING="$(cd "${1:?usage: commit-updates.sh <incoming directory>}" && pwd)"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# The version a tracked file names, or nothing if it has none or does not exist.
version_of() {
  local file="$1"
  [[ -f "$file" ]] || return 0
  case "$file" in
    *.lock) awk 'NR == 1 { sub(/,$/, "", $3); print $3 }' "$file" ;;
    *.rb) awk '$1 == "version" { gsub(/"/, "", $2); print $2; exit }' "$file" ;;
    *.json) jq -r '.version' "$file" ;;
  esac
}

while read -r repo package version <&3; do
  if [[ " ${SKIP:-} " == *" $package "* ]]; then
    echo "::warning::$package is left for the next run, because a job that worked on it failed"
    continue
  fi

  changed_version=false
  for file in "lock/$package.lock" "Casks/$package.rb" "bucket/$package.json"; do
    [[ -f "$INCOMING/$file" ]] || continue
    old="$(version_of "$file")"
    new="$(version_of "$INCOMING/$file")"
    if [[ "$new" != "$version" ]]; then
      echo "::error::$file is for $new, but $package is at $version"
      exit 1
    fi
    if [[ -n "$old" && "$old" != "$new" ]]; then
      changed_version=true
    fi

    # A file that is already published must keep its checksum.
    if [[ "$file" == *.lock && -f "$file" && "$old" == "$new" ]]; then
      altered="$(awk '!/^#/ && NF == 2 { if (FNR == NR) before[$2] = $1; else if ($2 in before && before[$2] != $1) print $2 }' \
        "$file" "$INCOMING/$file")"
      if [[ -n "$altered" ]]; then
        echo "::error::Published files of $package $version changed without a new version: $altered"
        exit 1
      fi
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
    title="Record the published files of $package $version"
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
    if grep --quiet --line-regexp "lock/$package.lock" <<<"$staged"; then
      echo "On packages.yasan.glass:"
      grep --invert-match '^#' "lock/$package.lock" | sed 's/^/  /'
      sed -n 's/^# \([0-9a-f]\{64\}  .*\)$/  \1/p' "lock/$package.lock"
    fi
  } >"$INCOMING/message"
  git commit --quiet --file "$INCOMING/message"
  echo "Committed: $title"
done 3<"$INCOMING/versions.txt"
