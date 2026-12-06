cask "kepko-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.8.5"
  sha256 arm:          "fd887dbf4d9b456ec937d7afab13454a92b8909df5c628caa8dab7d2201a27d5",
         arm64_linux:  "1bde88ce1b652c8ad0b84242b38721feff47f1f9b8e7581d416e113445a9ca1b",
         x86_64_linux: "0e5c75d314a394a0a14679183488f099aa6e652c3ae486c7309e3251d294c62a"

  on_macos do
    url "https://github.com/yasan-org/kepko/releases/download/#{version}/kepko-sample-macos-#{version}.dmg"

    depends_on arch: :arm64

    app "Kepko.app"

    caveats <<~EOS
      Kepko is currently ad-hoc signed and has not been notarized by Apple.
      macOS may require approval under System Settings -> Privacy & Security
      before the first launch.
    EOS
  end
  on_linux do
    url "https://github.com/yasan-org/kepko/releases/download/#{version}/kepko-sample-linux-#{arch}-#{version}.tar.gz"

    binary "Kepko/bin/Kepko", target: "kepko-sample"
  end

  name "Kepko"
  desc "Explore the Kepko design system for Compose Multiplatform"
  homepage "https://github.com/yasan-org/kepko"

  livecheck do
    url :url
    strategy :github_latest
  end
end
