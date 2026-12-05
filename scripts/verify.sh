#!/usr/bin/env bash
# Checks a build from scripts/build.sh the way a client would: serves it locally, then reads it with apt and Flatpak
# and verifies every signature against the published key.
#
# Usage: scripts/verify.sh <output directory>
set -euo pipefail

OUT="$(cd "${1:?usage: verify.sh <output directory>}" && pwd)"
PORT=8089
URL="http://127.0.0.1:$PORT"

WORK="$(mktemp -d)"
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$OUT" >/dev/null 2>&1 &
SERVER=$!
trap 'kill "$SERVER" 2>/dev/null || true; rm -rf "$WORK"' EXIT
for _ in {1..30}; do
  kill -0 "$SERVER" 2>/dev/null || { echo "The local server did not start; is port $PORT in use?" >&2; exit 1; }
  curl -fsS --output /dev/null "$URL/versions.txt" 2>/dev/null && break
  sleep 1
done
curl -fsS --output /dev/null "$URL/versions.txt"

# Every app in versions.txt must be in every repository, for both architectures.
EXPECTED="$(cut -d' ' -f2 "$OUT/versions.txt" | sort)"
[[ -n "$EXPECTED" ]] || { echo "versions.txt lists no apps" >&2; exit 1; }
expect_all() {
  local where="$1" found="$2"
  if [[ "$found" != "$EXPECTED" ]]; then
    printf '%s does not hold exactly the expected packages.\nExpected:\n%s\nFound:\n%s\n' "$where" "$EXPECTED" "$found" >&2
    exit 1
  fi
}

echo "== apt"
mkdir -p "$WORK/apt/lists/partial" "$WORK/apt/archives/partial"
echo "deb [signed-by=$OUT/key.gpg] $URL/apt stable main" >"$WORK/apt/sources.list"
for arch in amd64 arm64; do
  apt_options=(
    -o "Dir::Etc::sourcelist=$WORK/apt/sources.list"
    -o "Dir::Etc::sourceparts=-"
    -o "Dir::State::lists=$WORK/apt/lists"
    -o "Dir::Cache=$WORK/apt"
    -o "Dir::Cache::archives=$WORK/apt/archives"
    -o "APT::Architecture-Variants="
    -o "Debug::NoLocking=1"
    -o "APT::Architecture=$arch"
    -o "APT::Architectures=$arch"
  )
  rm -rf "$WORK/apt/lists"/*_dists_*
  apt-get "${apt_options[@]}" update
  packages="$(grep --no-filename '^Package: ' "$WORK"/apt/lists/*_Packages | cut -d' ' -f2 | sort -u)"
  expect_all "apt ($arch)" "$packages"
  for package in $packages; do
    apt-cache "${apt_options[@]}" policy "$package"
    (cd "$WORK/apt/archives" && apt-get "${apt_options[@]}" download "$package")
  done
done

echo "== rpm"
export GNUPGHOME="$WORK/gnupg"
mkdir -m 700 "$GNUPGHOME"
gpg --batch --quiet --import "$OUT/key.asc"
curl -fsS "$URL/rpm/repodata/repomd.xml" -o "$WORK/repomd.xml"
curl -fsS "$URL/rpm/repodata/repomd.xml.asc" -o "$WORK/repomd.xml.asc"
gpg --batch --verify "$WORK/repomd.xml.asc" "$WORK/repomd.xml"
rpm --dbpath "$WORK/rpmdb" --import "$OUT/key.asc"
for arch in x86_64 aarch64; do
  names="$(rpm --query --package --nosignature --queryformat '%{ARCH} %{NAME}\n' "$OUT"/rpm/packages/*.rpm |
    awk -v arch="$arch" '$1 == arch { print $2 }' | sort)"
  expect_all "rpm ($arch)" "$names"
done
for rpm in "$OUT"/rpm/packages/*.rpm; do
  # An unsigned package also passes --checksig, with "digests OK" alone.
  rpm --dbpath "$WORK/rpmdb" --checksig "$rpm" | tee "$WORK/checksig"
  grep --quiet "signatures OK" "$WORK/checksig" || { echo "$rpm is not signed" >&2; exit 1; }
done
unset GNUPGHOME

echo "== flatpak"
export FLATPAK_USER_DIR="$WORK/flatpak"
flatpak remote-add --user --gpg-import="$OUT/key.gpg" verify "$URL/flatpak/repo/"
flatpak remote-ls --user --arch='*' --columns=ref verify | tee "$WORK/refs"
for ref in "$OUT"/flatpak/*.flatpakref; do
  app_id="$(basename "$ref" .flatpakref)"
  for arch in x86_64 aarch64; do
    grep --quiet "$app_id/$arch/" "$WORK/refs" || { echo "$app_id is missing for $arch" >&2; exit 1; }
  done
done

refs="$(find "$OUT/flatpak" -maxdepth 1 -name '*.flatpakref' | wc -l)"
apps="$(wc -l <<<"$EXPECTED")"
if [[ "$refs" -ne "$apps" ]]; then
  echo "The Flatpak repository has $refs apps, expected $apps" >&2
  exit 1
fi

echo "All repositories verified"
