# Packages

Linux package repositories for Yasan Glass apps, served from <https://packages.yasan.glass>.

| App | Package | Flatpak ID |
| --- | --- | --- |
| [Kepko](https://github.com/yasan-org/kepko) sample | `kepko-sample` | `glass.yasan.kepko.sample` |
| [Toolkit](https://github.com/yasan-org/toolkit) sample | `toolkit-sample` | `glass.yasan.toolkit.sample` |
| [Orbit Compose Multiplatform](https://github.com/yasan-org/orbit-compose-multiplatform) catalog | `orbit-compose-multiplatform-catalog` | `glass.yasan.orbit.catalog` |

Every package is built for x86_64 and arm64 and signed with the key at <https://packages.yasan.glass/key.asc>:

```
54EE FF39 232D 1189 68DE  4680 9822 BA69 844C CF8A
```

On macOS and Linux the apps are also available through [Homebrew](https://github.com/yasan-org/homebrew-tap).

## Debian, Ubuntu and derivatives

```sh
sudo install -d -m 0755 /etc/apt/keyrings
sudo curl -fsSL https://packages.yasan.glass/key.gpg -o /etc/apt/keyrings/yasan-glass.gpg
sudo curl -fsSL https://packages.yasan.glass/apt/yasan-glass.sources -o /etc/apt/sources.list.d/yasan-glass.sources
sudo apt update
sudo apt install kepko-sample
```

## Fedora, RHEL and derivatives

```sh
sudo curl -fsSL https://packages.yasan.glass/rpm/yasan-glass.repo -o /etc/yum.repos.d/yasan-glass.repo
sudo dnf install kepko-sample
```

## openSUSE

```sh
sudo zypper addrepo https://packages.yasan.glass/rpm/yasan-glass.repo
sudo zypper install kepko-sample
```

## Flatpak

Install one app, adding the repository and [Flathub](https://flathub.org/setup) (for the runtime) on the way:

```sh
flatpak install https://packages.yasan.glass/flatpak/glass.yasan.kepko.sample.flatpakref
```

Or add the repository and install from it:

```sh
flatpak remote-add --if-not-exists yasan-glass https://packages.yasan.glass/flatpak/yasan-glass.flatpakrepo
flatpak install yasan-glass glass.yasan.kepko.sample
```

## How it works

The [Publish](.github/workflows/publish.yml) workflow runs hourly, and on every push to `main`. When an app in [`apps.txt`](apps.txt) has a new release, it:

1. downloads the `.deb`, `.rpm` and `.flatpak` assets of each app's latest release ([`scripts/build.sh`](scripts/build.sh));
2. builds an apt repository, an rpm repository and a Flatpak repository from them, and signs all three;
3. reads the result back with apt, rpm and Flatpak ([`scripts/verify.sh`](scripts/verify.sh));
4. uploads it to the Cloudflare R2 bucket behind `packages.yasan.glass`.

Each run rebuilds the repositories from scratch, so they hold only the latest release of each app. A release is picked up once all of its Linux packages are attached; until then the previous one stays published.

```
key.asc, key.gpg                signing key, armored and binary
versions.txt                    the releases the repositories were built from
apt/dists/stable/…              apt indexes
apt/pool/main/…                 .deb files
rpm/repodata/…                  rpm indexes
rpm/packages/…                  .rpm files
flatpak/repo/…                  Flatpak (OSTree) repository
flatpak/*.flatpakrepo|ref       Flatpak repository and app descriptions
```

### Adding an app

Add a line to [`apps.txt`](apps.txt). The app's releases must carry `<package>-linux-<x86_64|arm64>-<tag>.deb`, `.rpm` and `.flatpak` assets; the newest release that has all of them is the one published.

### Secrets

| Secret | Value |
| --- | --- |
| `GPG_PRIVATE_KEY` | The armored private signing key, without a passphrase |
| `R2_ACCOUNT_ID` | Cloudflare account ID |
| `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | An R2 API token with *Object Read & Write* on the `packages` bucket |
