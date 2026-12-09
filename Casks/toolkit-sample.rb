cask "toolkit-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.7.26"
  sha256 arm:          "7b73b9b9058beb41a45e20342f3db0eabc4aea74a24c31d8e14fa069806729a5",
         arm64_linux:  "92e13172256d8af458cb0f213a30086e24a7e1712b7a45039db1c31359e3691d",
         x86_64_linux: "2392c75c25e6511a40c3f32316ec89f3af509cf51c1ae1a7e6cf25629c919761"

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
