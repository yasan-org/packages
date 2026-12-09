cask "kepko-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.8.8"
  sha256 arm:          "615ae5394b4fe198c252fe5bcdec1077b9b30dfa774bd6c4a97aa8f6b8f3ee2a",
         arm64_linux:  "4ba79709084c8f6cd4a8abf5216884d337d1f55f105669f8de083670010cf366",
         x86_64_linux: "13645b39d2de8ae94fa62f86b61cc76aab745c23bdf35b05cfe35c4350748959"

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
