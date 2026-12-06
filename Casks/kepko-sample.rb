cask "kepko-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.8.7"
  sha256 arm:          "5710c8750c6c6ac95cca249e95acc896c4e669627441955dfc82c4d0d5f6681a",
         arm64_linux:  "a7830c02cdcc106a9b70c5c57599a64cce4ffca7fd51305378f275972aec4d53",
         x86_64_linux: "eee0b866bba62477c26b110ed9633ca435b7b1d33711a4dcc69ef65be8eedc5a"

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
