# Releasing

1. Review the source diff and changelog. Include no real provider data or credentials.
2. Run `swift test`; optionally regenerate fixture screenshots.
3. Build using `./scripts/package.sh <x.y.z>`. Verify both architectures, the bundle's signature, and the SHA-256 file. Extract the ZIP and smoke-test the application.
4. Publish the tested source commit and attach the ZIP and checksum to its matching GitHub release tag. Clearly indicate preview status, test scope, signing and notarization state.
5. Validate the publicly downloaded files against the checksums and confirm CI status.

Distribution-quality releases require a Developer ID Application signing identity and Apple notarization. The build script accepts `SIGN_IDENTITY` for a hardened runtime signature; notarization and stapling require a separately configured Apple developer setup. Do not ask users to disable system protections.
