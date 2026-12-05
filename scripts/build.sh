#!/usr/bin/env bash
# Builds the signed apt, rpm and Flatpak repositories from the latest release of every app in apps.txt.
#
# Usage: GPG_KEY_ID=<fingerprint> scripts/build.sh <output directory>
#
# Needs: gh, gpg (with the secret key imported), dpkg-deb, apt-ftparchive, rpm, rpmsign, createrepo_c, flatpak, ostree.
set -euo pipefail

OUT="${1:?usage: build.sh <output directory>}"
KEY="${GPG_KEY_ID:?set GPG_KEY_ID to the fingerprint of the signing key}"
BASE_URL="${BASE_URL:-https://packages.yasan.glass}"
NAME="yasan-glass"
TITLE="Yasan Glass"
FLATHUB="https://dl.flathub.org/repo/flathub.flatpakrepo"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ -e "$OUT" && -n "$(ls -A "$OUT")" ]]; then
  echo "Output directory $OUT is not empty" >&2
  exit 1
fi
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

sign() {
  gpg --batch --yes --local-user "$KEY" --digest-algo SHA256 "$@"
}

# --- Download -------------------------------------------------------------------------------------------------------

"$ROOT/scripts/versions.sh" >"$OUT/versions.txt"

# versions.sh lists only releases that carry every package, so a failed download is an error, not a reason to skip.
while read -r repo package tag <&3; do
  gh release download "$tag" --repo "$repo" --dir "$WORK/downloads/$package" \
    --pattern "$package-linux-*-$tag.deb" \
    --pattern "$package-linux-*-$tag.rpm" \
    --pattern "$package-linux-*-$tag.flatpak"
done 3<"$OUT/versions.txt"

shopt -s nullglob
debs=("$WORK"/downloads/*/*.deb)
rpms=("$WORK"/downloads/*/*.rpm)
bundles=("$WORK"/downloads/*/*.flatpak)
shopt -u nullglob

if [[ "${#debs[@]}" == 0 ]]; then
  echo "No app has a complete set of Linux packages" >&2
  exit 1
fi

# --- Signing key ----------------------------------------------------------------------------------------------------

# Users trust the key committed to this repository, so refuse to sign with any other.
committed="$(gpg --batch --show-keys --with-colons "$ROOT/key.asc")"
if ! grep --quiet "^fpr:.*:$KEY:" <<<"$committed"; then
  echo "Signing key $KEY is not the key in key.asc" >&2
  exit 1
fi
gpg --batch --armor --export "$KEY" >"$OUT/key.asc"
gpg --batch --export "$KEY" >"$OUT/key.gpg"
KEY_BASE64="$(base64 -w0 "$OUT/key.gpg")"

# --- apt ------------------------------------------------------------------------------------------------------------

APT="$OUT/apt"
for deb in "${debs[@]}"; do
  name="$(dpkg-deb --field "$deb" Package)"
  version="$(dpkg-deb --field "$deb" Version)"
  arch="$(dpkg-deb --field "$deb" Architecture)"
  pool="$APT/pool/main/${name:0:1}/$name"
  mkdir -p "$pool"
  mv "$deb" "$pool/${name}_${version}_${arch}.deb"
done

(
  cd "$APT"
  for arch in amd64 arm64; do
    index="dists/stable/main/binary-$arch"
    mkdir -p "$index"
    # Uncompressed only: the name never changes, and a CDN that caches .gz would serve a stale index.
    apt-ftparchive --arch "$arch" packages pool >"$index/Packages"
  done
  apt-ftparchive \
    -o "APT::FTPArchive::Release::Origin=$TITLE" \
    -o "APT::FTPArchive::Release::Label=$TITLE" \
    -o "APT::FTPArchive::Release::Suite=stable" \
    -o "APT::FTPArchive::Release::Codename=stable" \
    -o "APT::FTPArchive::Release::Architectures=amd64 arm64" \
    -o "APT::FTPArchive::Release::Components=main" \
    release dists/stable >"$WORK/Release"
  mv "$WORK/Release" dists/stable/Release
  sign --clearsign --output dists/stable/InRelease dists/stable/Release
  sign --armor --detach-sign --output dists/stable/Release.gpg dists/stable/Release
)

cat >"$APT/$NAME.sources" <<EOF
Types: deb
URIs: $BASE_URL/apt
Suites: stable
Components: main
Signed-By: /etc/apt/keyrings/$NAME.gpg
EOF

# --- rpm ------------------------------------------------------------------------------------------------------------

RPM="$OUT/rpm"
mkdir -p "$RPM/packages"
for rpm in "${rpms[@]}"; do
  nevra="$(rpm --query --package --nosignature --queryformat '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}' "$rpm")"
  mv "$rpm" "$RPM/packages/$nevra.rpm"
done

rpmsign --define "_gpg_name $KEY" --define "_gpg_digest_algo sha256" --addsign "$RPM"/packages/*.rpm
createrepo_c "$RPM"
sign --armor --detach-sign --output "$RPM/repodata/repomd.xml.asc" "$RPM/repodata/repomd.xml"

cat >"$RPM/$NAME.repo" <<EOF
[$NAME]
name=$TITLE
baseurl=$BASE_URL/rpm
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=$BASE_URL/key.asc
EOF

# --- Flatpak --------------------------------------------------------------------------------------------------------

FLATPAK="$OUT/flatpak"
mkdir -p "$FLATPAK"
ostree init --mode=archive-z2 --repo="$FLATPAK/repo"
for bundle in "${bundles[@]}"; do
  flatpak build-import-bundle --no-update-summary --gpg-sign="$KEY" "$FLATPAK/repo" "$bundle"
done
flatpak build-update-repo --title="$TITLE" --gpg-sign="$KEY" "$FLATPAK/repo"

cat >"$FLATPAK/$NAME.flatpakrepo" <<EOF
[Flatpak Repo]
Title=$TITLE
Url=$BASE_URL/flatpak/repo/
Homepage=https://yasan.glass
GPGKey=$KEY_BASE64
EOF

# One .flatpakref for each app, so that it installs with a single command.
ostree refs --repo="$FLATPAK/repo" | awk -F/ '$1 == "app" { print $2, $4 }' | sort -u |
  while read -r app_id branch; do
    cat >"$FLATPAK/$app_id.flatpakref" <<EOF
[Flatpak Ref]
Name=$app_id
Branch=$branch
Title=$app_id
Url=$BASE_URL/flatpak/repo/
RuntimeRepo=$FLATHUB
IsRuntime=false
SuggestRemoteName=$NAME
GPGKey=$KEY_BASE64
EOF
  done

echo "Built in $OUT:"
find "$OUT" -path "$FLATPAK/repo" -prune -o -type f -print | sort
