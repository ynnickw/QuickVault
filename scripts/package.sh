#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:-0.2.0}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Use a numeric version (e.g. 0.2.0)." >&2; exit 2; }
out="$PWD/dist"
mkdir -p "$out"
stage="$(mktemp -d "$out/.stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/VaultPanel.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Providers"
for arch in arm64 x86_64; do
  swift build --scratch-path ".build/package-$arch" -c release --arch "$arch" --product VaultPanel
  bin="$(swift build --scratch-path ".build/package-$arch" -c release --arch "$arch" --show-bin-path)/VaultPanel"
  cp "$bin" "$stage/VaultPanel-$arch"
done
lipo -create "$stage/VaultPanel-arm64" "$stage/VaultPanel-x86_64" -output "$app/Contents/MacOS/VaultPanel"
chmod 755 "$app/Contents/MacOS/VaultPanel"
cp Resources/Info.plist "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $version" "$app/Contents/Info.plist"
cp Resources/VaultPanel.icns "$app/Contents/Resources/VaultPanel.icns"
cp Resources/Providers/*.png "$app/Contents/Resources/Providers/"
cp Resources/VaultPanel.png "$app/Contents/Resources/VaultPanel.png"
cp LICENSE THIRD_PARTY_NOTICES.md "$app/Contents/Resources/"
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"
else
  codesign --force --sign - "$app"
fi
codesign --verify --strict "$app"
architectures="$(lipo -archs "$app/Contents/MacOS/VaultPanel")"
[[ " $architectures " == *" arm64 "* && " $architectures " == *" x86_64 "* ]] || { echo "Universal build missing an architecture." >&2; exit 1; }
plutil -lint "$app/Contents/Info.plist"
zip="$out/VaultPanel-$version-macos-universal.zip"
ditto -c -k --keepParent "$app" "$zip"
(cd "$out"; shasum -a 256 "$(basename "$zip")" > "$(basename "$zip").sha256")
printf '\nRelease files:\n%s\n%s\n' "$zip" "$zip.sha256"
