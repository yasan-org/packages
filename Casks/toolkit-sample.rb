cask "toolkit-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.7.27"
  sha256 arm:          "23436320374dfb4f93edcfd4ad15eeefd2ce9c71adacd6f45259edb9eb9ebd6c",
         arm64_linux:  "1d6dea17647ef85c1ef8c68625e4a68b9c3d375830ad1ada0894c31d37bc84b6",
         x86_64_linux: "ae3af8fc1df224ef15247af78062344cc12c1fa85459de8a394d008b98ff1bf8"

  on_macos do
    url "https://github.com/yasan-org/toolkit/releases/download/#{version}/toolkit-sample-macos-#{version}.dmg"

    depends_on arch: :arm64

    app "Toolkit.app"

    caveats <<~EOS
      Toolkit is currently ad-hoc signed and has not been notarized by Apple.
      macOS may require approval under System Settings -> Privacy & Security
      before the first launch.
    EOS
  end
  on_linux do
    url "https://github.com/yasan-org/toolkit/releases/download/#{version}/toolkit-sample-linux-#{arch}-#{version}.tar.gz"

    binary "Toolkit/bin/Toolkit", target: "toolkit-sample"
  end

  name "Toolkit"
  desc "Explore the Toolkit libraries for Kotlin Multiplatform"
  homepage "https://github.com/yasan-org/toolkit"

  livecheck do
    url :url
    strategy :github_latest
  end
end
