cask "orbit-compose-multiplatform-catalog" do
  arch arm: "arm64", intel: "x86_64"

  version "0.40.5"
  sha256 arm:          "c3591caca91ee0813a8cd24fe79d4d2639400c85a2c7086143dc3dc2a03d9307",
         arm64_linux:  "b9e43ae8a7c9216e692bef8f03dee8d49b39c6d9e22a722384cf14964cd87fcb",
         x86_64_linux: "b47ba56df6d3e2c0d2af7515ebf466ba63d2815209fb17d3d7d49d676e10081a"

  on_macos do
    url "https://github.com/yasan-org/orbit-compose-multiplatform/releases/download/#{version}/orbit-compose-multiplatform-catalog-macos-#{version}.dmg"

    depends_on arch: :arm64

    app "Orbit Catalog.app"

    caveats <<~EOS
      Orbit Compose Multiplatform Catalog is currently ad-hoc signed and has not
      been notarized by Apple. macOS may require approval under System Settings ->
      Privacy & Security before the first launch.
    EOS
  end
  on_linux do
    url "https://github.com/yasan-org/orbit-compose-multiplatform/releases/download/#{version}/orbit-compose-multiplatform-catalog-linux-#{arch}-#{version}.tar.gz"

    binary "Orbit Catalog/bin/Orbit Catalog", target: "orbit-compose-multiplatform-catalog"
  end

  name "Orbit Compose Multiplatform Catalog"
  desc "Browse Orbit components for Compose Multiplatform"
  homepage "https://github.com/yasan-org/orbit-compose-multiplatform"

  livecheck do
    url :url
    strategy :github_latest
  end
end
