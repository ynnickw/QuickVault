<div align="center">
  <img src="docs/quickvault-icon.png" width="80" height="80" alt="">
  <h1>QuickVault</h1>
  <p>Find the right login and copy it from the Mac menu bar.</p>
  <a href="https://github.com/ynnickw/QuickVault/actions/workflows/ci.yml"><img src="https://github.com/ynnickw/QuickVault/actions/workflows/ci.yml/badge.svg?branch=main" alt="macOS CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-333333" alt="macOS 14 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-333333" alt="MIT license"></a>
  <p><strong><a href="https://github.com/ynnickw/QuickVault/releases/download/v2.4.1/QuickVault-2.4.1-macos-universal.zip">Download for Mac</a></strong> · <a href="#install-with-homebrew">Homebrew</a> · <a href="#connect-a-provider">Connect</a> · <a href="docs/providers.md">Add a provider</a> · <a href="https://github.com/ynnickw/QuickVault/releases">Releases</a></p>
  <img src="docs/demo.gif" width="432" alt="Expand a login, copy the displayed handle, then search for GitHub and copy saved fields.">
  <p><sub>Sample logins with the panel set to stay open after copying. <a href="docs/screenshots/search.png">Dark</a> · <a href="docs/screenshots/light.png">Light</a> · <a href="docs/screenshots/detail.png">Details</a> · <a href="docs/screenshots/locked.png">Unlock</a></sub></p>
</div>

QuickVault is a read-only companion for Proton Pass and 1Password. Press **⌃⇧Space**, unlock with Touch ID or your Mac password, and type a service or project. Press **Return** to copy the selected password, then **⌘V** to paste. Reopening the panel during an unlocked session reuses your search and login list.

## Install

**[Download QuickVault 2.4.1 for Mac](https://github.com/ynnickw/QuickVault/releases/download/v2.4.1/QuickVault-2.4.1-macos-universal.zip)** · [Checksum](https://github.com/ynnickw/QuickVault/releases/download/v2.4.1/QuickVault-2.4.1-macos-universal.zip.sha256) · [Release notes](https://github.com/ynnickw/QuickVault/releases/tag/v2.4.1)

Requires macOS 14 or later. The universal app runs on Apple silicon and Intel, is signed with Developer ID and is notarized by Apple. No Xcode required.

Unzip the download, drag **QuickVault.app** into **Applications**, and open it. Quit any older copy first. Look for the stacked lock in the menu bar. [Verify the download](SECURITY.md#verify-a-download) if you want to check its checksum and signature.

### Install with Homebrew

The [QuickVault cask](https://github.com/ynnickw/QuickVault/blob/main/Casks/quickvault.rb) downloads the signed app from this project’s GitHub release. These commands [trust only this cask](https://docs.brew.sh/Tap-Trust) in the project tap.

```sh
brew tap ynnickw/quickvault https://github.com/ynnickw/QuickVault.git
brew trust --cask ynnickw/quickvault/quickvault
brew install --cask ynnickw/quickvault/quickvault
open -a QuickVault
```

Quit before updating with `brew upgrade --cask ynnickw/quickvault/quickvault`. If you used the earlier source formula, quit QuickVault and run `brew uninstall --formula ynnickw/quickvault/quickvault` before switching to the cask.

<details>
<summary>Build from source with Xcode 15 or later</summary>

[Download the tagged source](https://github.com/ynnickw/QuickVault/archive/refs/tags/v2.4.1.zip) and open Terminal in the extracted directory. Run

```sh
./scripts/package.sh
open dist
```

Extract the universal ZIP and move the app to Applications. Local builds use an ad hoc signature. The [source formula](Formula/quickvault.rb) also remains available with `brew install --formula ynnickw/quickvault/quickvault` after granting the formula separate trust.

</details>

## Connect a provider

On first launch, choose a manager in **Settings → Providers**. Copy the install command if needed, use **Open Terminal**, and finish sign-in with the provider. Return to Settings and click **Connect**. QuickVault verifies access after Mac authentication. If you have several accounts, choose one in the panel. Switching managers locks the current session.

<p align="center"><img src="docs/screenshots/providers.png" width="448" alt="Settings showing provider selection, installation status, a copyable sign-in command and Connect"></p>

| Provider | Setup | Available actions |
| --- | --- | --- |
| <img src="Resources/Providers/protonpass.png" width="17" alt=""> Proton Pass | Install the [official CLI](https://protonpass.github.io/pass-cli/get-started/installation/) and run `pass-cli login`. Unlock the CLI in Terminal if your session requires it. The desktop app is optional. | Search active logins by title or vault. Copy password, username, or email when populated. |
| <img src="Resources/Providers/onepassword.png" width="17" alt=""> 1Password | Install the [official CLI](https://developer.1password.com/docs/cli/get-started/). Sign in to 1Password for Mac, enable [desktop app integration](https://developer.1password.com/docs/cli/app-integration/), and select an account if prompted. | Search Login and Password items by title, vault, or website domain. Copy the password or a login's username. |

Your provider handles its own prompts. QuickVault checks the CLI signature. By default it fetches individual fields when you copy them. A request can take a few seconds. Click the button again or press **Esc** to cancel.

For instant copies in QuickVault 2.4, enable **Settings → Security → Cache login fields while unlocked**. For a verified Proton Pass session without a CLI lock, this reads all active logins at unlock and keeps passwords, usernames and emails encrypted in memory until QuickVault locks. Proton Business can record these as reads. The first load can take several seconds. Press **⌘R** to refresh changed passwords. While the cache is loading or unavailable, buttons can still request individual fields.

## Projects and copy actions

Click a row or use the arrow keys to reveal its copy buttons. Click the expanded row for details.

- **Click the displayed handle or address** to copy the exact text instantly. It comes from the title and can differ from a saved field.
- **Copy username** (⌘U) and **Copy password** (Return) use the saved fields. Use the envelope (⌘E) for a saved email. When a cached login has an email and no username, the first button says **Copy email**.
- Repeating the same copy in a verified Proton session can reuse the unchanged, unexpired clipboard. Refresh with **⌘R** to request an updated value.

After copying a username, email or displayed handle, click your login form and paste. QuickVault keeps the same row open so you can click **Copy password** next. Use **×** to dismiss it sooner. If you're working in another app, the panel closes when the clipboard timer expires.

Use **All projects** to filter by vault or favorites. Right-click a row to assign a local icon to all vaults of the same name.

## Settings

[General](docs/screenshots/settings.png) · [Providers](docs/screenshots/providers.png) · [Shortcuts](docs/screenshots/shortcuts.png) · [Security](docs/screenshots/security.png)

Right-click the menu bar icon and choose **Settings**, or press **⌘,** with QuickVault open. Changes apply immediately.

- **General** controls appearance, opening at login, Dock visibility and what happens after a copy. QuickVault starts in the menu bar. Turn on **Show in Dock** to also see it in the Dock and app switcher. Turn off **Close after copying a password** to keep the panel open after a password copy.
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
| **Esc** | Cancel an unlock or copy, go back, clear the search or close the panel |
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
