#!/usr/bin/env bash
# Builds the signed apt, rpm, Flatpak and pacman repositories from the latest release of every app in apps.txt.
#
# Usage: GPG_KEY_ID=<fingerprint> scripts/build.sh <output directory>
#
# Needs: gh, gpg (with the secret key imported), dpkg-deb, apt-ftparchive, rpm, rpmsign, createrepo_c, flatpak, ostree,
# bsdtar and docker.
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

# Notes a file of the output directory as belonging to a package, for its lock file.
record() {
  local package="$1" file="$2"
  mkdir -p "$WORK/lock"
  echo "${file#"$OUT/"}" >>"$WORK/lock/$package.files"
}

# --- Download -------------------------------------------------------------------------------------------------------

"$ROOT/scripts/versions.sh" >"$OUT/versions.txt"

# versions.sh lists only releases that carry every package, so a failed download is an error, not a reason to skip.
while read -r repo package tag <&3; do
  gh release download "$tag" --repo "$repo" --dir "$WORK/downloads/$package" \
    --pattern "$package-linux-*-$tag.deb" \
    --pattern "$package-linux-*-$tag.rpm" \
    --pattern "$package-linux-*-$tag.flatpak" \
    --pattern "$package-linux-*-$tag.pkg.tar.zst"
done 3<"$OUT/versions.txt"

shopt -s nullglob
debs=("$WORK"/downloads/*/*.deb)
rpms=("$WORK"/downloads/*/*.rpm)
bundles=("$WORK"/downloads/*/*.flatpak)
pacman_packages=("$WORK"/downloads/*/*.pkg.tar.zst)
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
  record "$name" "$pool/${name}_${version}_${arch}.deb"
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
rpm --dbpath "$WORK/rpmdb" --import "$OUT/key.asc"

# What a package holds, whether it is signed or not: the digests of its header and payload.
rpm_content() {
  rpm --query --package --nosignature --queryformat '%{SHA256HEADER} %{PAYLOADDIGEST} %{SIGMD5}' "$1"
}

# Says why the package the site serves under this name cannot be kept, or nothing if it can.
rpm_published() {
  local nevra="$1" content="$2" served="$3" check
  if [[ ! "$content" =~ [0-9a-f]{32} ]]; then
    echo "the new package has no digest to compare ($content)"
  elif ! curl -fsSL --output "$served" "$BASE_URL/rpm/packages/$nevra.rpm" 2>/dev/null; then
    echo "it is not published yet"
  elif [[ "$(rpm_content "$served")" != "$content" ]]; then
    echo "the published package holds something else ($(rpm_content "$served") instead of $content)"
  else
    check="$(rpm --dbpath "$WORK/rpmdb" --checksig "$served" 2>&1 || true)"
    if ! grep --quiet "signatures OK" <<<"$check"; then
      echo "the published package has no good signature ($check)"
    fi
  fi
}

# A published file never changes: signing a package again gives the same package different bytes. So a package
# that the site already serves, with a good signature, is taken from there instead of being signed again.
unsigned=()
for rpm in "${rpms[@]}"; do
  name="$(rpm --query --package --nosignature --queryformat '%{NAME}' "$rpm")"
  nevra="$(rpm --query --package --nosignature --queryformat '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}' "$rpm")"
  served="$WORK/served.rpm"
  rm -f "$served"
  reason="$(rpm_published "$nevra" "$(rpm_content "$rpm")" "$served")"
  if [[ -z "$reason" ]]; then
    echo "Keeping the published $nevra.rpm"
    mv "$served" "$RPM/packages/$nevra.rpm"
    rm "$rpm"
  else
    echo "Signing $nevra.rpm: $reason"
    mv "$rpm" "$RPM/packages/$nevra.rpm"
    unsigned+=("$RPM/packages/$nevra.rpm")
  fi
  record "$name" "$RPM/packages/$nevra.rpm"
done

if [[ "${#unsigned[@]}" != 0 ]]; then
  rpmsign --define "_gpg_name $KEY" --define "_gpg_digest_algo sha256" --addsign "${unsigned[@]}"
fi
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
  before="$(ostree refs --repo="$FLATPAK/repo")"
  flatpak build-import-bundle --no-update-summary --gpg-sign="$KEY" "$FLATPAK/repo" "$bundle"
  # The folder a bundle was downloaded to is named after its package.
  package="$(basename "$(dirname "$bundle")")"
  mkdir -p "$WORK/lock"
  comm -13 <(sort <<<"$before") <(ostree refs --repo="$FLATPAK/repo" | sort) | while read -r ref; do
    echo "$(ostree rev-parse --repo="$FLATPAK/repo" "$ref")  $ref" >>"$WORK/lock/$package.flatpak"
  done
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

# --- pacman ---------------------------------------------------------------------------------------------------------

# Not every app publishes a pacman package yet, so this repository holds the ones that do.
PACMAN="$OUT/arch"
for package in "${pacman_packages[@]}"; do
  info="$(bsdtar -xOf "$package" .PKGINFO)"
  name="$(awk -F' = ' '$1 == "pkgname" { print $2 }' <<<"$info")"
  version="$(awk -F' = ' '$1 == "pkgver" { print $2 }' <<<"$info")"
  arch="$(awk -F' = ' '$1 == "arch" { print $2 }' <<<"$info")"
  mkdir -p "$PACMAN/$arch"
  mv "$package" "$PACMAN/$arch/$name-$version-$arch.pkg.tar.zst"
  record "$name" "$PACMAN/$arch/$name-$version-$arch.pkg.tar.zst"
  sign --detach-sign --output "$PACMAN/$arch/$name-$version-$arch.pkg.tar.zst.sig" \
    "$PACMAN/$arch/$name-$version-$arch.pkg.tar.zst"
done

if [[ "${#pacman_packages[@]}" != 0 ]]; then
  for arch in x86_64 aarch64; do
    if [[ ! -d "$PACMAN/$arch" ]]; then
      echo "No pacman package for $arch" >&2
      exit 1
    fi
    # repo-add only exists on Arch Linux. It writes the database as an archive with a link beside it; a file server
    # needs the database itself under the name pacman asks for.
    docker run --rm --volume "$PACMAN/$arch:/repo" --env "OWNER=$(id -u):$(id -g)" archlinux:latest bash -c '
      set -euo pipefail
      cd /repo
      repo-add --quiet '"$NAME"'.db.tar.gz *.pkg.tar.zst
      rm '"$NAME"'.db '"$NAME"'.files
      mv '"$NAME"'.db.tar.gz '"$NAME"'.db
      mv '"$NAME"'.files.tar.gz '"$NAME"'.files
      chown "$OWNER" '"$NAME"'.db '"$NAME"'.files
    '
    sign --detach-sign --output "$PACMAN/$arch/$NAME.db.sig" "$PACMAN/$arch/$NAME.db"
    sign --detach-sign --output "$PACMAN/$arch/$NAME.files.sig" "$PACMAN/$arch/$NAME.files"
  done
fi

# --- Lock files -----------------------------------------------------------------------------------------------------

# One record for each app of exactly what this build serves. They are published with the repositories, and the
# workflow keeps a copy of each in the lock folder of the git repository.
mkdir -p "$OUT/lock"
while read -r repo package tag <&3; do
  if [[ ! -s "$WORK/lock/$package.files" ]]; then
    echo "No published file was recorded for $package" >&2
    exit 1
  fi
  {
    echo "# $package $tag, as served by $BASE_URL"
    echo "# A record written by the Publish workflow. No package manager reads this file."
    echo "# Release: https://github.com/$repo/releases/tag/$tag"
    echo "#"
    echo "# SHA-256 and path on the site. Check a download with: sha256sum --check"
    (cd "$OUT" && sort "$WORK/lock/$package.files" | xargs -d '\n' sha256sum)
    if [[ -s "$WORK/lock/$package.flatpak" ]]; then
      echo "#"
      echo "# Flatpak commits"
      sort -k2 "$WORK/lock/$package.flatpak" | sed 's/^/# /'
    fi
  } >"$OUT/lock/$package.lock"
done 3<"$OUT/versions.txt"

echo "Built in $OUT:"
find "$OUT" -path "$FLATPAK/repo" -prune -o -type f -print | sort
