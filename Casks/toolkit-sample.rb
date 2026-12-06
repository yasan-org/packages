cask "toolkit-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.7.25"
  sha256 arm:          "d214e8574713bbcf8284ce295c35d6592def137e67d17e79d2d7fdd4078164c2",
         arm64_linux:  "9f15671576119e939a17938a24601a6a9a8219991807228dc01d4ca365f1cf57",
         x86_64_linux: "2c67dc61517a8bf4aec2f32d1725de21b21941c78a0c6f4f1bf89e8d2d090eac"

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
