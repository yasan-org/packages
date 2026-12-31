cask "kepko-sample" do
  arch arm: "arm64", intel: "x86_64"

  version "1.9.4"
  sha256 arm:          "e714406652f43427eaa90b8f46bd111f299366fcb2967f3d59ef0b0dd2023edc",
         arm64_linux:  "868dfa65c16f99fd605a1709716533b25b9d10ddec42f5632737f10e14b7e14f",
         x86_64_linux: "ad9f745de892b921559c1734763a31174a35a530702d0b61d84cc240293b7cb0"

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
