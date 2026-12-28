#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Use a numeric version (e.g. 2.0.0)." >&2; exit 2; }
out="$PWD/dist"
mkdir -p "$out"
stage="$(mktemp -d "$out/.stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/QuickVault.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Providers"
for arch in arm64 x86_64; do
  swift build --scratch-path ".build/package-$arch" -c release --arch "$arch" --product QuickVault
  bin="$(swift build --scratch-path ".build/package-$arch" -c release --arch "$arch" --show-bin-path)/QuickVault"
  cp "$bin" "$stage/QuickVault-$arch"
done
lipo -create "$stage/QuickVault-arm64" "$stage/QuickVault-x86_64" -output "$app/Contents/MacOS/QuickVault"
# SwiftPM's debug map embeds the absolute checkout and object paths.
xcrun strip -S -x "$app/Contents/MacOS/QuickVault"
chmod 755 "$app/Contents/MacOS/QuickVault"
cp Resources/Info.plist "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $version" "$app/Contents/Info.plist"
cp Resources/QuickVault.icns "$app/Contents/Resources/QuickVault.icns"
cp Resources/Providers/*.png "$app/Contents/Resources/Providers/"
cp Resources/QuickVault.png "$app/Contents/Resources/QuickVault.png"
cp LICENSE THIRD_PARTY_NOTICES.md "$app/Contents/Resources/"
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"
else
  codesign --force --sign - "$app"
fi
archive="QuickVault-$version-macos-universal.zip"
ditto -c -k --norsrc --keepParent "$app" "$stage/$archive"

# Verify exactly what a user gets after unpacking the download.
ditto -x -k "$stage/$archive" "$stage/verify"
unpacked="$stage/verify/QuickVault.app"
codesign --verify --strict --all-architectures "$unpacked"
for logo in Resources/Providers/*.png; do
  cmp "$logo" "$unpacked/Contents/$logo"
done
architectures="$(lipo -archs "$unpacked/Contents/MacOS/QuickVault")"
if [[ " $architectures " != *" arm64 "* || " $architectures " != *" x86_64 "* ]]; then
  echo "Universal build missing an architecture." >&2
  exit 1
fi
plutil -lint "$unpacked/Contents/Info.plist"
if LC_ALL=C grep -aqF "$PWD/" "$unpacked/Contents/MacOS/QuickVault"; then
  echo "Release executable contains a local build path." >&2
  exit 1
fi
(
  cd "$stage"
  shasum -a 256 "$archive" > "$archive.sha256"
  shasum -a 256 -c "$archive.sha256"
)
mv "$stage/$archive" "$stage/$archive.sha256" "$out/"
printf '\nRelease files:\n%s\n%s\n' "$out/$archive" "$out/$archive.sha256"
