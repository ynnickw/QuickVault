# Contributing to QuickVault

## Bring your password manager

```sh
git clone https://github.com/ynnickw/QuickVault.git
cd QuickVault
./scripts/new-provider.swift ExampleVault
swift test --filter ExampleVaultProviderTests
```

Use your fork's URL to push your changes. The [provider guide](docs/providers.md) walks through the three methods, example tests and release checklist. Registration, a Settings card and placeholder artwork come with the starter. To suggest a manager without writing Swift, [open a provider request](https://github.com/ynnickw/QuickVault/issues/new?template=provider.yml).

## Development

- On macOS 14+ with Xcode 15+, open `Package.swift` or run `swift build`. Run `swift test` before submitting a PR. CI also checks the generator in an isolated copy with `./scripts/test-provider-generator.sh`.
- To test the complete app with resources, run `./scripts/package.sh` and extract the ZIP in `dist`. Quit any other copy before launching.
- Use `./scripts/demo.sh` to refresh screenshots and the README demo. The test harness renders SwiftUI with fictional logins and a private pasteboard. Review the images before submitting.
- To check glass button contrast on a Mac desktop, run `QUICKVAULT_POPOVER_TEST="$PWD/dist/popovers" swift test --filter testMenuBarPopoverContrast`. Leave the test popover active while it captures its own window with sample logins in System, Light and Dark modes.
- Prefer system frameworks and vendor-supported read-only integrations. Explain changes to permissions, dependencies or the trust boundary in your PR.
- Keep secrets, real provider responses and personal account details out of logs, fixtures, screenshots and issues. Report vulnerabilities [privately](SECURITY.md#reporting).
