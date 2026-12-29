cask "quickvault" do
  version "2.2.0"
  sha256 "774fab74b1fb8614d6227248ee9d7b5e39577e0de2ccdbbca966ef1335ac4c64"

  url "https://github.com/ynnickw/QuickVault/releases/download/v#{version}/QuickVault-#{version}-macos-universal.zip"
  name "QuickVault"
  desc "Find logins and copy credentials from the macOS menu bar"
  homepage "https://github.com/ynnickw/QuickVault"

  depends_on macos: :sonoma

  app "QuickVault.app"
end
