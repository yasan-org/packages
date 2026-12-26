cask "kepko-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.9.1"
  sha256 arm:          "4c01736b2f12098745c838f6b9310dba6bd84b18a32c4c250e2e5d53a52a0df7",
         arm64_linux:  "ec1faf0c5766304be6cf2679e45fd8df741c5e547a86f3db4df656e6f789cc26",
         x86_64_linux: "74b499367dcd68633b3cf0cb00283f401b23aff0c12c647f9568a19805f0469d"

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
