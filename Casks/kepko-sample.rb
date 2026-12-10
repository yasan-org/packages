cask "kepko-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.8.9"
  sha256 arm:          "5e52821302ba9a339a00b9a90c1283111df370fb9b0a3a87b87dc76231ba4f7b",
         arm64_linux:  "8f4548afa9fad001884afcf3cad6139f2b21ff9170e07505f3e018fe76876807",
         x86_64_linux: "9003b123011eb267cd40bffc7b33174ab02eff5d21b6857ab6bc847b5bd448ab"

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
