#!/usr/bin/env bash
# Checks a build from scripts/build.sh the way a client would: serves it locally, then reads it with apt, Flatpak and pacman
# and verifies every signature against the published key. The F-Droid repository is checked against the fingerprints
# committed to this repository.
#
# Usage: scripts/verify.sh <output directory>
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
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

echo "== pacman"
if [[ -d "$OUT/arch" ]]; then
  export GNUPGHOME="$WORK/gnupg"
  for arch in x86_64 aarch64; do
    for signature in "$OUT/arch/$arch"/*.sig; do
      gpg --batch --verify "$signature" "${signature%.sig}"
    done
    names="$(for package in "$OUT/arch/$arch"/*.pkg.tar.zst; do
      bsdtar -xOf "$package" .PKGINFO | awk -F' = ' '$1 == "pkgname" { print $2 }'
    done | sort)"
    listed="$(bsdtar -tf "$OUT/arch/$arch/yasan-glass.db" | awk -F/ 'NF == 2 && $2 == "desc" { print $1 }' |
      sed -E 's/-[^-]+-[^-]+$//' | sort)"
    if [[ -z "$names" || "$names" != "$listed" ]]; then
      printf 'The pacman database for %s does not list its packages.\nPackages:\n%s\nListed:\n%s\n' \
        "$arch" "$names" "$listed" >&2
      exit 1
    fi
    if [[ -n "${previous:-}" && "$previous" != "$names" ]]; then
      echo "The pacman repositories for x86_64 and aarch64 hold different packages" >&2
      exit 1
    fi
    previous="$names"
  done
  fingerprint="$(gpg --batch --show-keys --with-colons "$OUT/key.asc" | awk -F: '$1 == "fpr" { print $10; exit }')"
  unset GNUPGHOME

  # The same steps as in the readme, on Arch Linux itself. It only publishes an x86_64 image.
  docker run --rm --network host --volume "$OUT/key.asc:/key.asc:ro" \
    --env "FINGERPRINT=$fingerprint" --env "URL=$URL" archlinux:latest bash -c '
      set -euo pipefail
      pacman-key --init
      pacman-key --add /key.asc
      pacman-key --lsign-key "$FINGERPRINT"
      printf "[yasan-glass]\nSigLevel = Required\nServer = %s/arch/\$arch\n" "$URL" >>/etc/pacman.conf
      pacman -Sy --noconfirm
      packages="$(pacman -Slq yasan-glass)"
      [[ -n "$packages" ]]
      for package in $packages; do
        pacman -S --noconfirm "$package"
        test -x "/usr/bin/$package"
      done
    '
else
  echo "No app publishes a pacman package"
fi

echo "== fdroid"
# The apps that apps.txt gives an Android application ID, as "<package> <application ID>".
android_apps="$(awk '$1 !~ /^#/ && NF >= 3 { print $2, $3 }' "$ROOT/apps.txt")"
if [[ -n "$android_apps" ]]; then
  apksigner="$(command -v apksigner || true)"
  if [[ -z "$apksigner" ]]; then
    apksigner="$(find "${ANDROID_HOME:?set ANDROID_HOME, or put apksigner on the PATH}/build-tools" -name apksigner |
      sort --version-sort | tail -n 1)"
  fi
  [[ -n "$apksigner" ]] || { echo "The Android SDK has no build tools, so no apksigner" >&2; exit 1; }
  mkdir "$WORK/fdroid"

  # A client starts at entry.jar, which must be signed with the key whose fingerprint the readme gives.
  curl -fsS "$URL/fdroid/repo/entry.jar" -o "$WORK/fdroid/entry.jar"
  # jarsigner also warns that the certificate is self-signed, as every F-Droid key is, so only its verdict is shown.
  jarsigner -verify "$WORK/fdroid/entry.jar" >"$WORK/fdroid/jarsigner" 2>&1 || true
  if ! grep --line-regexp "jar verified." "$WORK/fdroid/jarsigner"; then
    echo "entry.jar has no good signature:" >&2
    cat "$WORK/fdroid/jarsigner" >&2
    exit 1
  fi
  signer="$(unzip -p "$WORK/fdroid/entry.jar" 'META-INF/*.RSA' | openssl pkcs7 -inform DER -print_certs |
    openssl x509 -outform DER | sha256sum | cut -d' ' -f1)"
  if [[ "$signer" != "$(tr -d '[:space:]' <"$ROOT/fdroid/fingerprint")" ]]; then
    echo "entry.jar is signed with $signer, not with the key in fdroid/fingerprint" >&2
    exit 1
  fi

  # entry.jar names the index, and the index names every APK.
  unzip -p "$WORK/fdroid/entry.jar" entry.json >"$WORK/fdroid/entry.json"
  curl -fsS "$URL/fdroid/repo$(jq --raw-output '.index.name' "$WORK/fdroid/entry.json")" -o "$WORK/fdroid/index.json"
  sha256sum --check --strict <<<"$(jq --raw-output '.index.sha256' "$WORK/fdroid/entry.json")  $WORK/fdroid/index.json"

  expected_ids="$(while read -r package app_id; do
    if grep --quiet --line-regexp --fixed-strings "$package" <<<"$EXPECTED"; then echo "$app_id"; fi
  done <<<"$android_apps" | sort)"
  indexed="$(jq --raw-output '.packages | keys[]' "$WORK/fdroid/index.json" | sort)"
  if [[ -z "$indexed" || "$indexed" != "$expected_ids" ]]; then
    printf 'The F-Droid index does not hold exactly the expected apps.\nExpected:\n%s\nFound:\n%s\n' \
      "$expected_ids" "$indexed" >&2
    exit 1
  fi

  # Every APK must be the file the index describes, signed with the key that this repository pins for the app.
  for app_id in $indexed; do
    # One key on the line of the field, or a list of keys below it. Nothing else in the file is 64 hex digits long.
    allowed="$(grep -v '^#' "$ROOT/fdroid/metadata/$app_id.yml" | grep -o -i -E '\b[0-9a-f]{64}\b' |
      tr 'A-F' 'a-f' || true)"
    [[ -n "$allowed" ]] || { echo "fdroid/metadata/$app_id.yml names no signing key" >&2; exit 1; }
    jq --raw-output --arg id "$app_id" '.packages[$id].versions[] | "\(.file.name) \(.file.sha256)"' \
      "$WORK/fdroid/index.json" >"$WORK/fdroid/versions"
    [[ -s "$WORK/fdroid/versions" ]] || { echo "The F-Droid index has no version of $app_id" >&2; exit 1; }
    while read -r name sha256; do
      curl -fsS "$URL/fdroid/repo$name" -o "$WORK/fdroid/app.apk"
      sha256sum --check --strict <<<"$sha256  $WORK/fdroid/app.apk"
      "$apksigner" verify --print-certs "$WORK/fdroid/app.apk" >"$WORK/fdroid/certs"
      # Older build tools write "Signer #1 certificate SHA-256 digest", newer ones "V3.0 Signer: certificate SHA-256
      # digest". A source stamp is not a signer of the APK.
      signers="$(grep -v '^Source Stamp' "$WORK/fdroid/certs" |
        sed -n -E 's/^.*Signer.* certificate SHA-256 digest: ([0-9A-Fa-f]{64})$/\1/p' | tr 'A-F' 'a-f' | sort -u)"
      [[ -n "$signers" ]] || { echo "apksigner names no signer of $name:" >&2; cat "$WORK/fdroid/certs" >&2; exit 1; }
      for signer in $signers; do
        if ! grep --quiet --line-regexp --fixed-strings "$signer" <<<"$allowed"; then
          echo "$name is signed with $signer, which is not a key in fdroid/metadata/$app_id.yml" >&2
          exit 1
        fi
        echo "$app_id: $name is signed with $signer"
      done
    done <"$WORK/fdroid/versions"
  done
else
  echo "No app publishes an Android package"
fi

echo "== lock file"
recorded="$(jq --raw-output '.packages | keys[]' "$OUT/packages.lock" | sort)"
if [[ "$recorded" != "$EXPECTED" ]]; then
  printf 'packages.lock does not record exactly the expected packages.\nExpected:\n%s\nRecorded:\n%s\n' \
    "$EXPECTED" "$recorded" >&2
  exit 1
fi
(cd "$OUT" && jq --raw-output '.. | objects | select(has("file")) | "\(.sha256)  \(.file)"' packages.lock |
  sha256sum --check --strict)

echo "All repositories verified"
