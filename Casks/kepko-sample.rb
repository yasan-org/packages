cask "kepko-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.9.3"
  sha256 arm:          "8fe30f9413ba350ba09b98e3379a5dd8a9244c1e0b2b0f080b0da1906e9b3437",
         arm64_linux:  "f22cee95b1c7897be52a9dd1b30cffa6d57938dee1112a7187343a07c6cc51f8",
         x86_64_linux: "f53e5c43962489453fd47fd5095028f0eefacb8162f0ea382f1d2a352e0dfc30"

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
