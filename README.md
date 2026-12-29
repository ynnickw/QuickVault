<div align="center">
  <img src="docs/quickvault-icon.png" width="80" height="80" alt="">
  <h1>QuickVault</h1>
  <p>Find the right login and copy it from the Mac menu bar.</p>
  <a href="https://github.com/ynnickw/QuickVault/actions/workflows/ci.yml"><img src="https://github.com/ynnickw/QuickVault/actions/workflows/ci.yml/badge.svg?branch=main" alt="macOS CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-333333" alt="macOS 14 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-333333" alt="MIT license"></a>
  <p><a href="#install">Install</a> · <a href="#connect-a-provider">Connect</a> · <a href="docs/providers.md">Add a provider</a> · <a href="https://github.com/ynnickw/QuickVault/releases">Releases</a></p>
  <img src="docs/demo.gif" width="432" alt="Unlock QuickVault, search for GitHub, inspect the Work login and copy the password.">
  <p><sub>Sample logins with the panel set to stay open after copying. <a href="docs/screenshots/search.png">Search</a> · <a href="docs/screenshots/detail.png">Details</a> · <a href="docs/screenshots/locked.png">Unlock</a></sub></p>
</div>

QuickVault is a read-only companion for Proton Pass and 1Password. Press **⌃⇧Space**, unlock with Touch ID or your Mac password, and type a service or project. Press **Return** to copy the selected password, then **⌘V** to paste. Reopening the panel during an unlocked session reuses your search and login list.

## Install

QuickVault 2.2 is a **source preview** for macOS 14 or later on Apple silicon and Intel. Building requires Xcode 15 or later with the macOS SDK. A Developer ID signed and notarized app download is pending.

### Install with Homebrew

Use the project’s own tap. Review the [formula](https://github.com/ynnickw/QuickVault/blob/main/Formula/quickvault.rb) before granting [Homebrew trust](https://docs.brew.sh/Tap-Trust). The formula downloads the pinned release, checks its SHA-256 and builds the app locally. The first build takes a few minutes.

```sh
brew tap ynnickw/quickvault https://github.com/ynnickw/QuickVault.git
brew trust --formula ynnickw/quickvault/quickvault
brew install ynnickw/quickvault/quickvault
quickvault
```

Launch it again with `quickvault`. Quit before running `brew upgrade ynnickw/quickvault/quickvault`. To remove the app, run `brew uninstall ynnickw/quickvault/quickvault`, then `brew untap ynnickw/quickvault`.

### Build from the GitHub ZIP

[Download the 2.2 source ZIP](https://github.com/ynnickw/QuickVault/releases/download/v2.2.0-preview.1/QuickVault-2.2.0-source.zip) ([SHA-256](https://github.com/ynnickw/QuickVault/releases/download/v2.2.0-preview.1/QuickVault-2.2.0-source.zip.sha256)) and open Terminal in the extracted folder, or clone this repository. See the [release notes](https://github.com/ynnickw/QuickVault/releases/tag/v2.2.0-preview.1) for checksum verification. Run the following commands.

```sh
./scripts/package.sh
open dist
```

Double-click the universal ZIP in Finder, move **QuickVault.app** to Applications and launch it. Quit an older copy before replacing it. The build uses a local ad hoc signature. Look for the stacked lock in the menu bar.

## Connect a provider

On first launch, choose a manager in **Settings → Providers**. Copy the install command if needed, use **Open Terminal**, and finish sign-in with the provider. Return to Settings and click **Connect**. QuickVault verifies access after Mac authentication. If you have several accounts, choose one in the panel. Switching managers locks the current session.

<p align="center"><img src="docs/screenshots/providers.png" width="448" alt="Settings showing provider selection, installation status, a copyable sign-in command and Connect"></p>

| Provider | Setup | Available actions |
| --- | --- | --- |
| <img src="Resources/Providers/protonpass.png" width="17" alt=""> Proton Pass | Install the [official CLI](https://protonpass.github.io/pass-cli/get-started/installation/) and run `pass-cli login`. Unlock the CLI in Terminal if your session requires it. The desktop app is optional. | Search active logins by title or vault. Copy password, username, or email when populated. |
| <img src="Resources/Providers/onepassword.png" width="17" alt=""> 1Password | Install the [official CLI](https://developer.1password.com/docs/cli/get-started/). Sign in to 1Password for Mac, enable [desktop app integration](https://developer.1password.com/docs/cli/app-integration/), and select an account if prompted. | Search Login and Password items by title, vault, or website domain. Copy the password or a login's username. |

Your provider handles its own prompts. QuickVault checks the CLI signature and requests individual values only when you choose to copy them. A displayed email comes from the login title and can differ from the saved field. Use **⌘E** or the **Email** button for the live field.

## Projects and copy actions

Use **All projects** to filter by vault or favorites. Click a service to copy its password, click a displayed address to copy that text, or click a project icon to see details. Right-click a row to assign a local icon to all vaults of the same name. By default, the panel closes after a successful copy.

## Settings

[General](docs/screenshots/settings.png) · [Providers](docs/screenshots/providers.png) · [Shortcuts](docs/screenshots/shortcuts.png) · [Security](docs/screenshots/security.png)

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

## Add a provider

In a checkout, run the starter and its tests with a name of your choice.

```sh
./scripts/new-provider.swift ExampleVault
swift test --filter ExampleVaultProviderTests
```

You get a registered Settings card, a placeholder icon, an adapter and synthetic tests. The [provider guide](docs/providers.md) explains how to connect the real client. You can also [request a provider](https://github.com/ynnickw/QuickVault/issues/new?template=provider.yml).

See [Contributing](CONTRIBUTING.md) for development and demo capture, the [changelog](CHANGELOG.md) for updates and [Releasing](RELEASING.md) for the signing checklist. Report security issues [privately](https://github.com/ynnickw/QuickVault/security/advisories/new).

## License

QuickVault is independent software under the [MIT license](LICENSE). The provider names and logos belong to their owners. See [third-party notices](THIRD_PARTY_NOTICES.md).
