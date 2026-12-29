# Changelog

## 2.4.2 · December 29, 2026

- Copy an email, username or displayed handle, then paste in another app with the same login still open. Click **Copy password** to finish or **×** to dismiss the panel. The clipboard timer limits how long it stays open in the background.
- Choose **Unlock QuickVault** or press **Return**. The panel shows when your Mac needs confirmation and when QuickVault is opening your vault. Press **Esc** or click **×** to cancel. The animation respects Reduce Motion.
- The menu bar uses a monochrome vault mark with a transparent background. Login rows show the project name without extra icons.

## 2.4.1 · December 29, 2026

- Keep copy buttons legible in the active menu bar panel in light and dark appearances, including after reopening it.
- Press **Return** to unlock or **Esc** to cancel. The compact unlock panel stays in place while QuickVault connects and loads your logins.

## 2.4.0 · December 29, 2026

- Click a login to reveal its copy buttons. Click the expanded row for details. Copy a displayed handle or address immediately, or use the named buttons for saved fields.
- Turn on **Settings → Security → Cache login fields while unlocked** for instant copies in a verified Proton Pass session without a CLI lock. This optional setting reads all active logins at unlock. Locking discards the encrypted cache. Press **⌘R** after changing a login.
- Show only populated fields for cached logins, with a full **Copy email** button when there’s no username.
- Search and copy with native Liquid Glass controls on macOS 26 and later. Copy feedback appears on the button so the panel stays steady.
- Repeat an identical copy without another CLI round trip while the verified Proton session and unexpired clipboard stay unchanged.
- Cancel a slow copy from its button or switch to a different action without a late response replacing your clipboard.

## 2.2.0 · December 29, 2026

- Connect in **Settings → Providers**. Choose a manager by logo, copy installation and sign-in commands, then verify access with your Mac. The panel keeps provider branding out of unlock, search and login details.
- Run `./scripts/new-provider.swift ExampleVault` to register a contributor starter with a Settings card, placeholder artwork and synthetic tests.
- Watch a short walkthrough and regenerate native screenshots with `./scripts/demo.sh`.
- Install the [Developer ID signed, Apple-notarized universal app](https://github.com/ynnickw/QuickVault/releases/tag/v2.2.0) directly or via the Homebrew cask. Source builds remain available.

### Also new since 0.3

- Open or hide QuickVault from any app with **⌃⇧Space**. Record a different shortcut or an optional global lock shortcut in Settings.
- Right-click the menu bar icon to reach Settings. Choose System, Light or Dark appearance, Dock visibility, launch at login, search retention and whether to close after a copy.
- Use **⌘K** for the selected login, **⌘F** for search and **Esc** to go back. See copy confirmation in the menu bar or the open panel.
- Adjust session and clipboard timers and choose whether to reuse the Proton Pass login index after authentication.
- Sort project names when the login list changes and reuse them during search.
- Filter by project and recognize logins by their project icons, service names and account labels. Click the service or press **Return** for its password. Click a displayed address to copy the text immediately. Use **⌘U** or **⌘E** for the provider's username or email field.
- Use one signed CLI request per field when the verified Proton session remains unchanged and has no CLI lock. Cancel a pending copy or copy something else without a late result overwriting the clipboard.
- Reopen to the same search and selection during the unlock window. Use **⌘R** to pick up changes from the provider or **⌘L** to clear the local session.
- Load up to four Proton Pass vaults concurrently and sort the index once per load. When the CLI has no session lock, the in-memory index can resume for up to 30 minutes after a fresh Mac unlock and provider identity check. The index contains login metadata only.
- Recognize the app by its stacked cards and keyhole icon.
- Verify the extracted universal app during packaging and omit local build paths and filesystem metadata from the ZIP.

## 0.3.0 — QuickVault

- Replace the app and in-panel icon with the selected original silver vault-drawer concept; regenerate the universal macOS iconset and fixture previews.
- Rename the application, package, resources, repository documentation and distribution assets to QuickVault.
- Configure the password provider in a dedicated native Settings window, not the menu-bar popup.
- Provider integrations and authentication behavior remain unchanged.

## 0.2.0 — Multi-provider preview

- Add Proton Pass via its official signed CLI and existing authenticated session.
- Explicit provider switcher with genuine 1Password and Proton Pass logos, per-provider field capabilities and independent account scope.
- Clear local state and reauthenticate when changing providers; detect changes to the active Proton CLI account.
- New AI-generated layered-panel icon, four-candidate design provenance, deterministic macOS icon export and updated screenshots.
- Verify live Proton Pass metadata and extend provider/session/clipboard tests.

## 0.1.0 — Preview

- Independent native macOS menu-bar app with a typed provider registry.
- First integration: 1Password via the official, signed CLI.
- Metadata search, favorites, account/vault selection and explicit username/password copy.
- Local biometric authentication, preserved popup through authorization, session and clipboard expiry.
- Universal macOS build, tests, documentation and reproducible packaging.
- Initial release is ad-hoc signed, not notarized; live signed-in account validation pending.
