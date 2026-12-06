#!/usr/bin/env bash
# Checks every cask of the tap: syntax, style, audit, latest version, and the checksum of each download.
# Usage: scripts/check-casks.sh
set -euo pipefail

TAP="${TAP:-yasan-org/packages}"

casks=()
for file in "$(brew --repository "$TAP")"/Casks/*.rb; do
  casks+=("$TAP/$(basename "$file" .rb)")
done
if [[ ! -f "$(brew --repository "$TAP")/Casks/${casks[0]##*/}.rb" ]]; then
  echo "::error::$TAP has no casks"
  exit 1
fi

brew readall --os=all --arch=all "$TAP"
brew style "${casks[@]}"
brew audit --cask --online "${casks[@]}"
brew livecheck --cask "${casks[@]}"
brew fetch --cask "${casks[@]}"
brew fetch --cask --os linux --arch intel "${casks[@]}"
brew fetch --cask --os linux --arch arm "${casks[@]}"
