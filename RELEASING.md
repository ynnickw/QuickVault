# Releasing QuickVault

## Prepare a version

1. Set `CFBundleShortVersionString` in `Resources/Info.plist` and update [the changelog](CHANGELOG.md). Use a new version for each release. Check for unfinished provider templates, private files or local paths.
2. Run `swift test`, `./scripts/test-provider-generator.sh`, `./scripts/demo.sh` and `./scripts/package.sh`. Review the synthetic demo and screenshots. Smoke-test a fresh install, upgrading, Mac authentication, provider selection, search, copy, lock and relaunch. Use disposable accounts.
3. Push the reviewed commit. Wait for **macOS CI** to pass on the exact commit you plan to tag. The CI packaging job uses ad hoc signing and never publishes a download.

## Source previews

Use a distinct prerelease tag such as `v2.2.0-preview.1`. Create the archive from the reviewed Git tree, never by zipping a working directory. Verify it builds from a fresh extraction.

```sh
version=2.2.0
zip="QuickVault-$version-source.zip"
mkdir -p dist
git archive --format=zip --prefix="QuickVault-$version/" -o "dist/$zip" HEAD
(cd dist && shasum -a 256 "$zip" > "$zip.sha256" && shasum -a 256 -c "$zip.sha256")
```

Publish the archive and checksum to a **GitHub prerelease**. State the Xcode requirement and signing status. Verify both files from the public URL. When updating the [Homebrew tap](https://docs.brew.sh/How-to-Create-and-Maintain-a-Tap), pin the exact asset URL, version and checksum in the formula, then install and run its test in a clean environment. Never publish a locally ad hoc signed app as a public build.

## Developer ID releases

The Apple team [Account Holder](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) creates the Developer ID Application identity. Make sure the certificate and matching private key are in the signing Mac's keychain. Keep all credentials outside the repo. Configure a Keychain profile using `xcrun notarytool store-credentials`, or provide `ASC_PRIVATE_KEY_PATH`, `ASC_KEY_ID` and `ASC_ISSUER_ID` in the environment.

```sh
security find-identity -v -p codesigning
export SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
export NOTARY_PROFILE="quickvault"
./scripts/notarize.sh
```

The script builds both architectures with hardened runtime and a secure timestamp. It submits the archive for [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution), staples the accepted ticket, repacks the app and checks the extracted signature, ticket and Gatekeeper assessment. Use only the final **dist/notarized** ZIP and SHA-256 file from a successful run.

Tag the tested commit, attach both files to a GitHub release and describe supported providers, permissions and signing status. Re-download both assets, verify the checksum, check the tag and bundle version, and test the quarantined download on a clean Mac. Point the README to the verified release. Update [the cask](Casks/quickvault.rb) with the version and SHA-256 of the notarized ZIP, and [the optional formula](Formula/quickvault.rb) with the tag's source tarball URL and its own SHA-256. Update the README download and checksum links, then publish the tap changes. Test a fresh cask install in an isolated app directory, verify the installed signature and ticket, and check upgrades and removal. Keep user preferences and custom icons on uninstall.
