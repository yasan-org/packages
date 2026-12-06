cask "kepko-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.8.4"
  sha256 arm:          "d62925e9d846df1ecfb642316466fc9a923f4d6528a3555b571b28a1a3efe519",
         arm64_linux:  "82b39047746eb390fae24eb2a8eca05893f402d4e52d0e1cb1adfbe40bdaf19a",
         x86_64_linux: "c9e7f1c082bde492fdf598cbc75c629df0c33714323d1f7c317f564c1c9f96d4"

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
