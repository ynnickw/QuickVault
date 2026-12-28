# Releasing

1. Set the version in `Resources/Info.plist`, finalize the matching changelog entry and update the README's availability and signing information. Review the source diff and confirm that screenshots use synthetic data.
2. Run `swift test` locally and verify the macOS CI workflow on the exact commit to be tagged. Keep live provider tests out of CI.
3. Run `./scripts/package.sh`. It reads the version from the plist, builds both architectures and verifies the extracted app before writing the ZIP and checksum in `dist/`. The default signature is ad hoc for local testing.
4. For public distribution, use a Developer ID Application identity with `SIGN_IDENTITY` to enable the hardened runtime and timestamp. Submit the signed archive to Apple for notarization. After acceptance, staple and validate the ticket on the app, repackage it and regenerate the checksum for the final ZIP. Verify the extracted app with Gatekeeper and smoke-test it on a Mac.
5. Tag the tested commit and attach the final ZIP and checksum to its GitHub release. Describe the release channel, supported systems, provider coverage, and signing status.
6. Download both public assets into a clean directory. Verify the checksum with `shasum -a 256 -c QuickVault-<version>-macos-universal.zip.sha256`, check the bundle version, and confirm that the tag resolves to the intended commit.

Keep signing keys and notarization credentials outside the repository. See [Apple's Developer ID guide](https://developer.apple.com/developer-id/).
