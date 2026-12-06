cask "toolkit-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.7.24"
  sha256 arm:          "4e5cb3ab80126cad58085a54c9675515af22e542cceb57f0754a8cc6ef40518d",
         arm64_linux:  "589f6b0cbf9580658d24a23ecf94b7df345b7574fa9c7f398141539b8774edbe",
         x86_64_linux: "a906eb6cfc99f5810fb43b17171f880766af6b1b9e6dbce088ce3c47b1c9c596"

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
