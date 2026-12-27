<p align="center">
  <img src="https://raw.githubusercontent.com/yasan-org/packages/main/assets/banner.png" alt="Banner"/>
</p>

# Packages

Packages for Yasan Glass apps: Linux on x86_64 and arm64, macOS on Apple Silicon through Homebrew, Windows through Scoop, and Android through F-Droid.

| App | Package | Flatpak ID |
| --- | --- | --- |
| [Kepko](https://github.com/yasan-org/kepko) sample | `kepko-sample` | `glass.yasan.kepko.sample` |
| [Toolkit](https://github.com/yasan-org/toolkit) sample | `toolkit-sample` | `glass.yasan.toolkit.sample` |
| [Orbit Compose Multiplatform](https://github.com/yasan-org/orbit-compose-multiplatform) catalog | `orbit-compose-multiplatform-catalog` | `glass.yasan.orbit.catalog` |

Add the repository once, then install any package from the table.

## Debian and Ubuntu

```sh
sudo install -d -m 0755 /etc/apt/keyrings
sudo curl -fsSL https://packages.yasan.glass/key.gpg -o /etc/apt/keyrings/yasan-glass.gpg
sudo curl -fsSL https://packages.yasan.glass/apt/yasan-glass.sources -o /etc/apt/sources.list.d/yasan-glass.sources
sudo apt update
```

```sh
sudo apt install kepko-sample
```

## Fedora and RHEL

```sh
sudo curl -fsSL https://packages.yasan.glass/rpm/yasan-glass.repo -o /etc/yum.repos.d/yasan-glass.repo
```

```sh
sudo dnf install kepko-sample
```

## openSUSE

```sh
sudo zypper addrepo https://packages.yasan.glass/rpm/yasan-glass.repo
```

```sh
sudo zypper install kepko-sample
```

## Arch Linux

Only `kepko-sample` is available for now.

```sh
curl -fsSL https://packages.yasan.glass/key.asc | sudo pacman-key --add -
sudo pacman-key --lsign-key 54EEFF39232D118968DE46809822BA69844CCF8A
printf '[yasan-glass]\nSigLevel = Required\nServer = https://packages.yasan.glass/arch/$arch\n' | sudo tee -a /etc/pacman.conf
```

```sh
sudo pacman -Sy kepko-sample
```

## Flatpak

```sh
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak remote-add --if-not-exists yasan-glass https://packages.yasan.glass/flatpak/yasan-glass.flatpakrepo
```

```sh
flatpak install yasan-glass glass.yasan.kepko.sample
```

## Homebrew

For macOS (Apple Silicon) and Linux.

```sh
brew tap yasan-org/packages https://github.com/yasan-org/packages
```

```sh
brew install --cask yasan-org/packages/kepko-sample
```

## Windows

With [Scoop](https://scoop.sh). Only `kepko-sample` is available for now.

```sh
scoop bucket add yasan-glass https://github.com/yasan-org/packages
```

```sh
scoop install yasan-glass/kepko-sample
```

## Android

With [F-Droid](https://f-droid.org). Only `kepko-sample` and `toolkit-sample` are available for now.

Add this repository in F-Droid, then install the apps from there:

```
https://packages.yasan.glass/fdroid/repo?fingerprint=2d1d19c168a4bc753da7e04f413f54c7dac6ab4231553b25150c1548bf707264
```

## Checksums

[packages.lock](packages.lock) lists the version and SHA-256 of every file served from <https://packages.yasan.glass>.

## Signing key

Packages are signed with the key at <https://packages.yasan.glass/key.asc>:

```
54EE FF39 232D 1189 68DE  4680 9822 BA69 844C CF8A
```

The F-Droid repository has its own key, whose fingerprint is in the address above.
