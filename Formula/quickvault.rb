class Quickvault < Formula
  desc "Find logins and copy credentials from the macOS menu bar"
  homepage "https://github.com/ynnickw/QuickVault"
  url "https://github.com/ynnickw/QuickVault/releases/download/v2.2.0-preview.1/QuickVault-2.2.0-source.zip"
  version "2.2.0-preview.1"
  sha256 "39e24403372a48db43e9908105572faca9c4e8cb675e9a3e702a13696b669217"
  license "MIT"

  depends_on xcode: ["15.0", :build]
  depends_on macos: :sonoma

  def install
    # Homebrew already sandboxes the build. macOS rejects SwiftPM's nested sandbox.
    inreplace "scripts/package.sh", "swift build --scratch-path", "swift build --disable-sandbox --scratch-path"
    system "./scripts/package.sh"
    archive = Dir["dist/QuickVault-*-macos-universal.zip"].fetch(0)
    system "/usr/bin/ditto", "-x", "-k", archive, libexec
    (bin/"quickvault").write <<~SH
      #!/bin/sh
      exec /usr/bin/open "#{opt_libexec}/QuickVault.app" --args "$@"
    SH
  end

  def caveats
    <<~EOS
      Start QuickVault with `quickvault`. Choose a password manager in Settings → Providers.
      Quit QuickVault before upgrading and relaunch it afterwards.
    EOS
  end

  test do
    app = libexec/"QuickVault.app"
    assert_path_exists bin/"quickvault"
    system "/usr/bin/codesign", "--verify", "--strict", "--all-architectures", app
    assert_equal %w[arm64 x86_64], shell_output("/usr/bin/lipo -archs '#{app}/Contents/MacOS/QuickVault'").split.sort
    assert_equal version.to_s.split("-").first,
                 shell_output("/usr/bin/plutil -extract CFBundleShortVersionString raw '#{app}/Contents/Info.plist'").strip
  end
end
