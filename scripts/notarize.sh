#!/bin/bash
# Build a Developer ID app, submit it to Apple, then verify the stapled download.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${SIGN_IDENTITY:?Set SIGN_IDENTITY to the full Developer ID Application identity}"
[[ "$SIGN_IDENTITY" == "Developer ID Application: "* ]] || { echo "Developer ID Application required." >&2; exit 1; }
if ! security find-identity -v -p codesigning | grep -F "\"$SIGN_IDENTITY\"" >/dev/null; then
  echo "The specified Developer ID identity is unavailable in the keychain." >&2
  exit 1
fi
if grep -R -q 'QUICKVAULT_PROVIDER_STARTER' Sources; then
  echo "Finish the provider implementation before signing." >&2
  exit 1
fi
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  auth=(--keychain-profile "$NOTARY_PROFILE")
else
  auth=(--key "${ASC_PRIVATE_KEY_PATH:?Set NOTARY_PROFILE or ASC_PRIVATE_KEY_PATH}" \
        --key-id "${ASC_KEY_ID:?}" --issuer "${ASC_ISSUER_ID:?}")
fi
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
zip="QuickVault-$version-macos-universal.zip"
out="$PWD/dist/notarized"
mkdir -p "$out"
stage="$(mktemp -d "$out/.notary.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
./scripts/package.sh
ditto -x -k "dist/$zip" "$stage"
app="$stage/QuickVault.app"
codesign --verify --strict --all-architectures --verbose=2 "$app"
codesign -dv --verbose=4 "$app" 2>&1 | grep -Fx "Authority=$SIGN_IDENTITY"
xcrun notarytool submit "dist/$zip" "${auth[@]}" --wait --no-progress --output-format json > "$stage/submission.json"
job="$(plutil -extract id raw -o - "$stage/submission.json")"
echo "Apple submission $job"
if [[ "$(plutil -extract status raw -o - "$stage/submission.json")" != Accepted ]]; then
  echo "Apple did not accept this upload. Use notarytool log with the submission ID." >&2
  exit 1
fi
xcrun stapler staple "$app"
ditto -c -k --norsrc --keepParent "$app" "$stage/$zip"
ditto -x -k "$stage/$zip" "$stage/unpacked"
check="$stage/unpacked/QuickVault.app"
codesign --verify --strict --all-architectures "$check"
xcrun stapler validate "$check"
spctl --assess --type execute --verbose=2 "$check"
syspolicy_check distribution "$check"
(
  cd "$stage"
  shasum -a 256 "$zip" > "$zip.sha256"
  shasum -a 256 -c "$zip.sha256"
  mv "$zip" "$zip.sha256" "$out/"
)
printf 'Verified release files in %s\n' "$out"
