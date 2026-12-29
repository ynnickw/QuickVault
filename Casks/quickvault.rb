cask "quickvault" do
  version "2.4.2"
  sha256 "7ffc40160afe9de7d565fd973d72acec1fa41340082cf5ef0252a9ce297fb01c"

  url "https://github.com/ynnickw/QuickVault/releases/download/v#{version}/QuickVault-#{version}-macos-universal.zip"
  name "QuickVault"
  desc "Find logins and copy credentials from the macOS menu bar"
  homepage "https://github.com/ynnickw/QuickVault"

  depends_on macos: :sonoma

  app "QuickVault.app"
end
