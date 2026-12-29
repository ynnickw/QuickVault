cask "quickvault" do
  version "2.4.0"
  sha256 "3e4e75571b132378a0bceed71ea6c9ac362e2b57f3df09c8c20272299bd55638"

  url "https://github.com/ynnickw/QuickVault/releases/download/v#{version}/QuickVault-#{version}-macos-universal.zip"
  name "QuickVault"
  desc "Find logins and copy credentials from the macOS menu bar"
  homepage "https://github.com/ynnickw/QuickVault"

  depends_on macos: :sonoma

  app "QuickVault.app"
end
