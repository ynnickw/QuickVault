cask "quickvault" do
  version "2.4.1"
  sha256 "95a3a1b7d3c31bda5f00ade3a4ae9aeefefcb170707f7734f53d2194fb58e7a5"

  url "https://github.com/ynnickw/QuickVault/releases/download/v#{version}/QuickVault-#{version}-macos-universal.zip"
  name "QuickVault"
  desc "Find logins and copy credentials from the macOS menu bar"
  homepage "https://github.com/ynnickw/QuickVault"

  depends_on macos: :sonoma

  app "QuickVault.app"
end
