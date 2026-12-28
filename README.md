<div align="center">
  <img src="docs/quickvault-icon.png" width="112" height="112" alt="QuickVault app icon">
  <h1>QuickVault</h1>
  <p><strong>Your passwords, your provider.</strong></p>
  <p>Native macOS menu-bar quick access for the password manager you already use.</p>
  <p><a href="https://github.com/ynnickw/QuickVault/releases">Download releases</a> · <a href="#getting-started">Getting started</a> · <a href="docs/providers.md">Provider architecture</a></p>
  <a href="https://github.com/ynnickw/QuickVault/actions/workflows/ci.yml"><img src="https://github.com/ynnickw/QuickVault/actions/workflows/ci.yml/badge.svg" alt="macOS CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-252b31" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/license-MIT-248c8f" alt="MIT license">
</div>

<p align="center">
  <img src="docs/screenshots/search.png" width="310" alt="Native search panel with example logins">
  <img src="docs/screenshots/detail.png" width="310" alt="Selected login with copy actions">
</p>
<p align="center"><sub>Actual SwiftUI renders using invented demonstration data. No real vault contents. <a href="docs/screenshots/settings.png">View provider settings.</a></sub></p>

QuickVault is not a password manager. It is a read-only, local interface over your chosen manager's supported integration. It does not migrate your vault or replace the provider's authentication.

## What you get

- A native menu-bar popup with instant search by title or vault, plus favorites and keyboard navigation. Website-domain search is available where the provider exposes domain metadata.
- Choose the provider in Settings. Switch vaults and accounts from the search panel.
- Copy the username, password, or supported email field of a selected item without bringing the provider's vault window to the foreground.
- Local macOS authentication; the panel stays open while a system or provider authorization prompt is displayed.
- Five-minute unlock window with search and selection preserved across opens. A recent Proton Pass index can resume after another Mac unlock and provider identity check. Manual lock and sleep clear it.
- Concealed clipboard metadata and best-effort clearing after 30 seconds if unchanged.
- Optional launch at login, no runtime package dependencies, and no background network service run by QuickVault.

## Providers

| Provider | Integration | Status |
| --- | --- | --- |
| <img src="Resources/Providers/onepassword.png" width="20" alt=""> 1Password | Official signed `op` CLI, desktop app integration | Preview (login/password items) |
| <img src="Resources/Providers/protonpass.png" width="20" alt=""> Proton Pass | Official signed `pass-cli`, existing CLI session | Preview (active login items; live metadata checked) |

The architecture is provider-independent; both providers are registered in this release. Additional providers can be added as reviewed, compiled-in adapters. We intentionally do not load arbitrary credential-access scripts.

## Getting started

**Requirements:** macOS 14+, Apple Silicon or Intel, and a supported password manager account with access to its official CLI.

### 1Password

1. Install `op` from the [official CLI guide](https://developer.1password.com/docs/cli/get-started/).
2. Sign in to 1Password for Mac, then enable **Settings → Developer → Integrate with 1Password CLI**. See [desktop integration](https://developer.1password.com/docs/cli/app-integration/).
3. Choose 1Password in QuickVault’s Settings, unlock with macOS authentication, and authorize the provider's own prompt if requested. Select an account if necessary.

### Proton Pass

1. Install the official `pass-cli` via the [CLI installation guide](https://protonpass.github.io/pass-cli/get-started/installation/) (requires a plan with CLI access).
2. Authenticate through the official CLI in your terminal. If you use a CLI session lock, unlock it through the CLI.
3. Choose Proton Pass in QuickVault’s Settings, then unlock with macOS authentication. QuickVault uses the existing CLI session; the Proton Pass desktop app does not need to remain open.

Proton Pass's metadata-only list does not expose website URLs, so title/vault search is available without reading secret fields. The two providers maintain independent sessions. Switching providers clears the current catalogue and clipboard owned by QuickVault, then requires a new local unlock.

### Open QuickVault

Obtain QuickVault from [GitHub Releases](https://github.com/ynnickw/QuickVault/releases) or build it locally. Launch it and select its stacked-lock icon in the macOS menu bar. Open **⋯ → Settings…** to select your provider; return to the menu bar, authenticate, and search. Click the key, person or envelope on a result to copy a password, username or email. Click the title for labeled actions. QuickVault returns you to the previous app so you can paste with **⌘V**.

Use **↑** and **↓** to select a login. **Return** copies the password, **⌘U** the username and **⌘E** the email when supported. **⌘R** refreshes the index and **⌘L** locks QuickVault.

QuickVault never asks for a provider password, Secret Key, or API token. Setup errors link to official provider documentation.

### Preview release notes

This release is **experimental**: native rendering, fixture-backed integration, vendor signature verification and packaging tests are automated. Proton Pass catalogue loading was verified against a real authenticated CLI; no real credential values were requested for testing. A live signed-in 1Password account has not yet been tested. Do not rely on this build as an independently audited security product.

The downloadable universal app is ad-hoc signed, not Developer ID–signed or notarized. macOS may reject downloaded builds. Do not disable Gatekeeper or weaken system security to run it; build from the reviewed source until notarized distribution is available.

## Build from source

Install Xcode Command Line Tools (macOS 14+ with Xcode 15.2+).

```sh
git clone https://github.com/ynnickw/QuickVault.git
cd QuickVault
swift test
./scripts/package.sh 2.0.0
```

The script builds both Intel and Apple Silicon binaries, combines them into a universal app, verifies the bundle signature and produces a ZIP and matching SHA-256 checksum in `dist/`. Extract and open the app bundle. For a Developer ID distribution build, supply a valid `SIGN_IDENTITY`; notarization must be performed separately.

Tests use invented credentials and a private test pasteboard, not your real clipboard or password vault. Re-render the actual UI with `QUICKVAULT_PREVIEW_DIR="$PWD/docs/screenshots" swift test`.

## Security and design

- Reads a metadata-only catalogue after explicit authentication. No bulk password or note retrieval.
- Uses provider-issued account/vault/item IDs and requests only the selected field.
- Verifies the CLI's Apple code signature and vendor team identity; no shell, arbitrary command strings, credentials in arguments, or inherited token/debug variables.
- No vault cache on disk, analytics, application network calls, or favicon lookups derived from your saved websites. The selected provider ID and optional login-item preference are the only app preferences.
- Provider authentication and storage remain the provider's responsibility. QuickVault's lock is local and does not sign out the provider or revoke an independently authorized CLI session.
- Clipboard clearing is best-effort: another app may capture a copied value, and system memory is not guaranteed to be securely zeroed. Protect your device, provider session, and clipboard history.

See [security policy](SECURITY.md), [provider architecture](docs/providers.md), [icon generation](docs/icon-generation/README.md), and [contributing](CONTRIBUTING.md) for details.

## License

MIT for the software. Provider branding is excluded; see [third-party notices](THIRD_PARTY_NOTICES.md). QuickVault is not affiliated with or endorsed by 1Password or Proton.
