cask "kepko-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.9.2"
  sha256 arm:          "314e88f435b415cc89c73e37ef64e2b5f19643705bc14cdab6e19da75217f890",
         arm64_linux:  "1b7397488783e6201d9c64580ec9f417cb384d168afe47b895c8d8183e22722e",
         x86_64_linux: "8ab82f22fd079099472847073ca356795e4181b5633fdcc1c04f74c95294d603"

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
