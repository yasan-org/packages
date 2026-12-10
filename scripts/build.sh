#!/usr/bin/env bash
# Builds the signed apt, rpm, Flatpak, pacman and F-Droid repositories from the latest release of every app in apps.txt.
#
# Usage: GPG_KEY_ID=<fingerprint> FDROID_KEYSTORE=<PKCS #12 file> FDROID_KEYSTORE_PASSWORD=<password> \
#   scripts/build.sh <output directory>
#
# Needs: gh, gpg (with the secret key imported), dpkg-deb, apt-ftparchive, rpm, rpmsign, createrepo_c, flatpak, ostree,
# bsdtar, docker, fdroid, keytool and the build tools of the Android SDK (found through ANDROID_HOME).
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

# Notes a file of the output directory for the lock file: record <package> <manager> <architecture> <file>.
# A fifth argument is the SHA-256 the file had before it was signed.
record() {
  jq --null-input --compact-output \
    --arg package "$1" --arg manager "$2" --arg arch "$3" --arg file "${4#"$OUT/"}" --arg unsigned "${5:-}" \
    '{ package: $package, manager: $manager, arch: $arch, file: $file }
      + (if $unsigned == "" then {} else { unsigned_sha256: $unsigned } end)' >>"$WORK/lock.jsonl"
}

# --- Download -------------------------------------------------------------------------------------------------------

"$ROOT/scripts/versions.sh" >"$OUT/versions.txt"

# versions.sh lists only releases that carry every package, so a failed download is an error, not a reason to skip.
while read -r repo package tag <&3; do
  gh release download "$tag" --repo "$repo" --dir "$WORK/downloads/$package" \
    --pattern "$package-linux-*-$tag.deb" \
    --pattern "$package-linux-*-$tag.rpm" \
    --pattern "$package-linux-*-$tag.flatpak" \
    --pattern "$package-linux-*-$tag.pkg.tar.zst" \
    --pattern "$package-android-$tag.apk" \
    --pattern "$package-android-$tag-[0-9]*.apk"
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
  record "$name" apt "$arch" "$pool/${name}_${version}_${arch}.deb"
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

# The lock file that the site serves now. It says which release file each published package was signed from.
published_lock="$WORK/published.lock"
if ! curl -fsSL --output "$published_lock" "$BASE_URL/packages.lock" 2>/dev/null || ! jq empty "$published_lock" 2>/dev/null; then
  echo '{}' >"$published_lock"
fi

# Says why the package the site serves under this name cannot be kept, or nothing if it can.
rpm_published() {
  local nevra="$1" unsigned="$2" served="$3" entry check
  entry="$(jq --compact-output --arg file "rpm/packages/$nevra.rpm" \
    '[.. | objects | select(.file? == $file)][0] // empty' "$published_lock")"
  if [[ -z "$entry" ]]; then
    echo "it is not published yet"
  elif [[ "$(jq --raw-output '.unsigned_sha256 // ""' <<<"$entry")" != "$unsigned" ]]; then
    echo "the published package was signed from a different release file"
  elif ! curl -fsSL --output "$served" "$BASE_URL/rpm/packages/$nevra.rpm" 2>/dev/null; then
    echo "the site does not serve it"
  elif [[ "$(sha256sum "$served" | cut -d' ' -f1)" != "$(jq --raw-output '.sha256' <<<"$entry")" ]]; then
    echo "the site serves a different file than its lock file names"
  else
    check="$(rpm --dbpath "$WORK/rpmdb" --checksig "$served" 2>&1 || true)"
    if ! grep --quiet "signatures OK" <<<"$check"; then
      echo "the published package has no good signature ($check)"
    fi
  fi
}

# A published file never changes: signing a package again gives the same package different bytes. So a package
# that the site already serves, signed from the same release file, is taken from there instead of being signed again.
unsigned=()
for rpm in "${rpms[@]}"; do
  name="$(rpm --query --package --nosignature --queryformat '%{NAME}' "$rpm")"
  arch="$(rpm --query --package --nosignature --queryformat '%{ARCH}' "$rpm")"
  nevra="$(rpm --query --package --nosignature --queryformat '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}' "$rpm")"
  release_sha256="$(sha256sum "$rpm" | cut -d' ' -f1)"
  served="$WORK/served.rpm"
  rm -f "$served"
  reason="$(rpm_published "$nevra" "$release_sha256" "$served")"
  if [[ -z "$reason" ]]; then
    echo "Keeping the published $nevra.rpm"
    mv "$served" "$RPM/packages/$nevra.rpm"
    rm "$rpm"
  else
    echo "Signing $nevra.rpm: $reason"
    mv "$rpm" "$RPM/packages/$nevra.rpm"
    unsigned+=("$RPM/packages/$nevra.rpm")
  fi
  record "$name" rpm "$arch" "$RPM/packages/$nevra.rpm" "$release_sha256"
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
  comm -13 <(sort <<<"$before") <(ostree refs --repo="$FLATPAK/repo" | sort) | while read -r ref; do
    jq --null-input --compact-output --arg package "$package" --arg arch "$(cut -d/ -f3 <<<"$ref")" \
      --arg ref "$ref" --arg commit "$(ostree rev-parse --repo="$FLATPAK/repo" "$ref")" \
      '{ package: $package, manager: "flatpak", arch: $arch, ref: $ref, commit: $commit }' >>"$WORK/lock.jsonl"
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
  record "$name" pacman "$arch" "$PACMAN/$arch/$name-$version-$arch.pkg.tar.zst"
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

# --- F-Droid --------------------------------------------------------------------------------------------------------

# "<package> <application ID>" for each app that apps.txt gives an Android application ID.
android_apps="$(awk '$1 !~ /^#/ && NF >= 3 { print $2, $3 }' "$ROOT/apps.txt")"

if [[ -n "$android_apps" ]]; then
  FDROID="$OUT/fdroid"
  mkdir -p "$FDROID" "$WORK/fdroid/repo"

  # Users trust the committed fingerprint, so refuse to sign with any other key.
  keystore="${FDROID_KEYSTORE:?set FDROID_KEYSTORE to the keystore that signs the F-Droid index}"
  : "${FDROID_KEYSTORE_PASSWORD:?set FDROID_KEYSTORE_PASSWORD to the password of the F-Droid keystore}"
  if [[ ! -f "$ROOT/fdroid/fingerprint" ]]; then
    echo "fdroid/fingerprint is missing: it holds the SHA-256 of the certificate that signs the F-Droid index" >&2
    exit 1
  fi
  committed="$(tr -d '[:space:]' <"$ROOT/fdroid/fingerprint")"
  # The fingerprint is the SHA-256 of the certificate. keytool reports errors on stdout.
  if ! keytool -exportcert -keystore "$keystore" -storepass:env FDROID_KEYSTORE_PASSWORD -alias "$NAME" \
    -file "$WORK/fdroid/certificate" >&2; then
    echo "Could not read the certificate of $NAME from the F-Droid keystore" >&2
    exit 1
  fi
  fingerprint="$(sha256sum "$WORK/fdroid/certificate" | cut -d' ' -f1)"
  if [[ "$fingerprint" != "$committed" ]]; then
    echo "F-Droid key $fingerprint is not the key in fdroid/fingerprint" >&2
    exit 1
  fi

  # F-Droid dates an app by the modification time of its APK, so set it to the time of the release.
  while read -r repo package tag <&3; do
    grep --quiet "^$package " <<<"$android_apps" || continue
    # The name ends at the tag, or at the version code after it.
    for apk in "$WORK/downloads/$package/$package-android-$tag"{,-[0-9]*}.apk; do
      [[ -f "$apk" ]] || continue
      touch -d "$(gh release view "$tag" --repo "$repo" --json publishedAt --jq '.publishedAt')" "$apk"
      mv "$apk" "$WORK/fdroid/repo/"
    done
  done 3<"$OUT/versions.txt"

  # fdroid cannot read the XML icons of the APKs, so the icons come from the metadata folders.
  cp -R "$ROOT/fdroid/metadata" "$WORK/fdroid/metadata"
  cp "$ROOT/fdroid/icon.png" "$WORK/fdroid/icon.png"
  cat >"$WORK/fdroid/config.yml" <<EOF
repo_url: $BASE_URL/fdroid/repo
repo_name: $TITLE
repo_description: Apps by $TITLE, as published in the releases of each app.
archive_older: 0
keystore: $keystore
repo_keyalias: $NAME
keystorepass: {env: FDROID_KEYSTORE_PASSWORD}
keypass: {env: FDROID_KEYSTORE_PASSWORD}
EOF
  # fdroid warns about a configuration that others can read.
  chmod 600 "$WORK/fdroid/config.yml"
  (cd "$WORK/fdroid" && fdroid update --use-date-from-apk)
  # A log of this run, which no client reads.
  rm -rf "$WORK/fdroid/repo/status"
  mv "$WORK/fdroid/repo" "$FDROID/repo"

  # fdroid silently generates an icon when it does not find this one.
  if ! cmp --silent "$ROOT/fdroid/icon.png" "$FDROID/repo/icons/icon.png"; then
    echo "The icon of the F-Droid repository is not fdroid/icon.png" >&2
    exit 1
  fi

  # fdroid silently leaves out an APK without metadata, or signed with a key its metadata does not name.
  while read -r package app_id; do
    files="$(jq --raw-output --arg id "$app_id" '.packages[$id].versions // {} | .[].file.name' \
      "$FDROID/repo/index-v2.json")"
    if [[ -z "$files" || "$files" == *$'\n'* ]]; then
      echo "The F-Droid index does not hold exactly one version of $app_id ($package):" >&2
      echo "its APK must name that application ID and be signed with the key in fdroid/metadata/$app_id.yml" >&2
      exit 1
    fi
    if ! jq --exit-status --arg id "$app_id" '.packages[$id].metadata.icon' "$FDROID/repo/index-v2.json" >/dev/null; then
      echo "$app_id has no icon in the F-Droid index: it belongs in fdroid/metadata/$app_id/en-US/icon.png" >&2
      exit 1
    fi
    record "$package" fdroid all "$FDROID/repo$files"
  done <<<"$android_apps"
  indexed="$(jq --raw-output '.packages | length' "$FDROID/repo/index-v2.json")"
  if [[ "$indexed" != "$(wc -l <<<"$android_apps" | tr -d ' ')" ]]; then
    echo "The F-Droid index holds $indexed apps, but apps.txt names these:" >&2
    echo "$android_apps" >&2
    exit 1
  fi
  # An APK outside the index would be served unchecked.
  served="$(find "$FDROID/repo" -maxdepth 1 -name '*.apk' | wc -l | tr -d ' ')"
  if [[ "$served" != "$indexed" ]]; then
    echo "The F-Droid repository holds $served APKs, but its index names $indexed" >&2
    exit 1
  fi
fi

# --- Lock file ------------------------------------------------------------------------------------------------------

# A record of exactly what this build serves for each app. It is published with the repositories, and the workflow
# keeps a copy of it in the git repository.
while read -r entry; do
  file="$(jq --raw-output '.file // empty' <<<"$entry")"
  if [[ -n "$file" ]]; then
    jq --compact-output --arg sha256 "$(sha256sum "$OUT/$file" | cut -d' ' -f1)" '. + { sha256: $sha256 }' <<<"$entry"
  else
    echo "$entry"
  fi
done <"$WORK/lock.jsonl" >"$WORK/lock-hashed.jsonl"

jq --null-input --rawfile versions "$OUT/versions.txt" --slurpfile entries "$WORK/lock-hashed.jsonl" --arg url "$BASE_URL" '
  {
    note: "What \($url) serves. Written by the Publish workflow as a record: no package manager reads this file.",
    packages: (
      [$versions | split("\n")[] | select(length > 0) | split(" ") | { repo: .[0], package: .[1], version: .[2] }]
      | map(. as $app | {
          key: $app.package,
          value: (
            { version: $app.version, release: "https://github.com/\($app.repo)/releases/tag/\($app.version)" }
            + (
              [$entries[] | select(.package == $app.package)]
              | group_by(.manager)
              | map({
                  key: .[0].manager,
                  value: (
                    sort_by(.arch)
                    | map({
                        key: .arch,
                        value: (
                          if .file then
                            { file, sha256 } + (if .unsigned_sha256 then { unsigned_sha256 } else {} end)
                          else
                            { ref, commit }
                          end
                        )
                      })
                    | from_entries
                  )
                })
              | from_entries
            )
          )
        })
      | from_entries
    )
  }' >"$OUT/packages.lock"

if ! jq --exit-status '.packages | length > 0 and all(.[]; has("apt") and has("rpm") and has("flatpak"))' \
  "$OUT/packages.lock" >/dev/null; then
  echo "packages.lock does not record every repository for every app:" >&2
  cat "$OUT/packages.lock" >&2
  exit 1
fi

echo "Built in $OUT:"
find "$OUT" -path "$FLATPAK/repo" -prune -o -type f -print | sort
