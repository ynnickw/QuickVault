<div align="center">
  <img src="docs/quickvault-icon.png" width="96" height="96" alt="">
  <h1>QuickVault</h1>
  <p>Search Proton Pass or 1Password and copy a login from the Mac menu bar.</p>
  <a href="https://github.com/ynnickw/QuickVault/actions/workflows/ci.yml"><img src="https://github.com/ynnickw/QuickVault/actions/workflows/ci.yml/badge.svg?branch=main" alt="macOS CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-252b31" alt="macOS 14 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-248c8f" alt="MIT license"></a>
  <p><a href="#build-from-source">Build from source</a> · <a href="#connect-a-provider">Provider setup</a> · <a href="CHANGELOG.md">Changelog</a> · <a href="https://github.com/ynnickw/QuickVault/releases">Releases</a></p>
  <img src="docs/screenshots/search.png" width="432" alt="QuickVault results showing services, accounts and projects">
  <p><sub>Native SwiftUI views with sample logins · <a href="docs/screenshots/locked.png">Unlock</a> · <a href="docs/screenshots/detail.png">Login details</a> · <a href="docs/screenshots/settings.png">General</a> · <a href="docs/screenshots/shortcuts.png">Shortcuts</a> · <a href="docs/screenshots/security.png">Security</a></sub></p>
</div>

QuickVault is a read-only companion for macOS 14 or later, on Apple silicon and Intel. Unlock with Touch ID or your Mac password and search by service, account label or project. Click the **service** to copy its password or click the **displayed address** to copy that text instantly. By default, the panel closes after a successful copy so you can paste with **⌘V**.

Each project corresponds to a provider vault. Use **All projects** to filter by project or favorites. Click a project icon to see full login details. Right-click a row to change the project icon or request a specific field from the provider. Custom icons stay on this Mac and apply to vaults with the same name.

**QuickVault 2 is available from source.** The downloads on GitHub are earlier previews. The default local build uses an ad-hoc signature. Apple signing and notarization are pending.

## Build from source

Install Xcode with the macOS SDK and command-line tools. Clone the repository and run the tests and packaging script.

```sh
git clone https://github.com/ynnickw/QuickVault.git
cd QuickVault
swift test
./scripts/package.sh
open dist
```

Extract the universal ZIP, move **QuickVault.app** to Applications, and open it. Look for the stacked lock in the menu bar. If you're upgrading, quit the running copy before replacing the app.

The packaging script checks the signature and both architectures on the extracted app, then writes a SHA-256 checksum alongside the ZIP. For distribution steps, see [Releasing](RELEASING.md).

## Connect a provider

Choose a password manager in **⋯ → Settings → General**. The checkmark identifies the active provider. Its logo also appears when you unlock and search. Switching managers locks QuickVault.

Open **Setup guides** for installation instructions without switching providers. The refresh button checks for supported CLIs in `/opt/homebrew/bin` and `/usr/local/bin`. **CLI installed** means the command is available. The provider handles sign-in separately.

| Provider | Setup | Available actions |
| --- | --- | --- |
| <img src="Resources/Providers/protonpass.png" width="17" alt=""> Proton Pass | Install the [official CLI](https://protonpass.github.io/pass-cli/get-started/installation/) and run `pass-cli login`. Unlock the CLI in Terminal if your session requires it. The desktop app is optional. | Search active logins by title or vault. Copy password, username, or email when populated. |
| <img src="Resources/Providers/onepassword.png" width="17" alt=""> 1Password | Install the [official CLI](https://developer.1password.com/docs/cli/get-started/). Sign in to 1Password for Mac, enable [desktop app integration](https://developer.1password.com/docs/cli/app-integration/), and select an account if prompted. | Search Login and Password items by title, vault, or website domain. Copy the password or a login's username. |

Your provider handles its own prompts. QuickVault checks the CLI signature and requests individual values only when you choose to copy them. A displayed email comes from the login title and can differ from the saved field. Use **⌘E** or the **Email** button for the live field.

## Settings

Right-click the menu bar icon and choose **Settings**, or press **⌘,** with QuickVault open. Changes apply immediately.

- **General** controls appearance, opening at login, Dock visibility and what happens after a copy. QuickVault starts in the menu bar. Turn on **Show in Dock** to also see it in the Dock and app switcher. Turn off **Close panel after copying** to copy several fields in sequence.
- **Shortcuts** lets you record global shortcuts for showing the panel and locking QuickVault. Use at least two modifiers with a letter, number or Space. Press **Esc** to cancel or **Delete** to clear a binding. If macOS reports a conflict, choose another combination.
- **Security** sets the session duration (1–15 minutes) and clipboard lifetime (10 seconds–2 minutes). The defaults are 5 minutes and 30 seconds. You can also turn off the Proton Pass login index between sessions.

## Keyboard shortcuts

| Key | Action |
| --- | --- |
| **⌃⇧Space** | Show or hide QuickVault from any app (customizable) |
| **↑** / **↓** | Select a result |
| **Return** | Unlock from the locked panel, or copy the selected password from search |
| **⌘U** / **⌘E** | Copy the username or email when supported |
| **⌘K** / **⌘F** | Open login details or return to the search field |
| **Esc** | Cancel a pending copy, go back, clear the search or close the panel |
| **⌘R** | Refresh logins after a change in your provider |
| **⌘L** | Lock and clear the local session |
| **⌘,** | Open Settings |

## What stays on the Mac

- By default, reopening the panel while unlocked restores the search, project filter and selection. Turn off **Remember search while unlocked** to start fresh. A first load can take several seconds, especially with many vaults.
- For Proton Pass sessions without a CLI lock, QuickVault can reuse an in-memory login index for up to 30 minutes from loading. Resuming after timeout requires another Mac unlock and a matching live provider identity. Manual lock, sleep, switching providers, and quitting clear the index.
- QuickVault never saves login records or credential values to disk. Custom artwork is saved by project name in the QuickVault application support folder. Copied values are marked as concealed and cleared after the selected interval if unchanged. Other clipboard tools can still read copied data.

The test suite uses synthetic credentials and a private pasteboard. Live checks covered Proton Pass metadata. Signed-in 1Password use, Touch ID, and pasting real credentials into another app still need hands-on validation. See the [security policy](SECURITY.md) and [provider architecture](docs/providers.md).

## Contributing

Read [Contributing](CONTRIBUTING.md) for testing and provider requirements. To render the native screenshots with sample data, run `QUICKVAULT_PREVIEW_DIR="$PWD/docs/screenshots" swift test`. The [icon tooling](docs/icon-generation/README.md) is optional.

Report security issues [privately on GitHub](https://github.com/ynnickw/QuickVault/security/advisories/new). Keep credentials, vault contents, and account identifiers out of issues and screenshots.

## License

QuickVault is independent software under the [MIT license](LICENSE). The provider names and logos belong to their owners. See [third-party notices](THIRD_PARTY_NOTICES.md).
