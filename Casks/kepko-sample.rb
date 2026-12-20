cask "kepko-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.9.0"
  sha256 arm:          "aa68dfe839b6ceb3e08eb19876d0fd3c4615aeb4ea4869049bf8c6504695d01b",
         arm64_linux:  "b3b4e2bf3fd84209978a34444e5abfd0cc9dd2b0d879c4c3a2c90ba987b4c84f",
         x86_64_linux: "7e6e2214b2128bb24dda9b7080a283244facd7c77cd8f532853195852346e067"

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
