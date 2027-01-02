cask "toolkit-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "2.0.0"
  sha256 arm:          "4adc08af98464fd5f4503bb7224f85834ad77892f0ffdca45322010647c10c10",
         arm64_linux:  "3c92913d711b98e1a3df984ea1a57f5215970774747b2ecb3fd10b457ccb4bc6",
         x86_64_linux: "fdbcb0176799e563db3db2b1fea39708378b5e10967fc2c8caf0220d916b7af9"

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
