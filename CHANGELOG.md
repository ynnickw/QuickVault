# Changelog

## Unreleased · QuickVault 2.0.0

- Filter by project and recognize logins by their project icons, service names and account labels. Click the service or press **Return** for its password. Click a displayed address to copy the text immediately. Use **⌘U** or **⌘E** for the provider's username or email field.
- Use one signed CLI request per field when the verified Proton session remains unchanged and has no CLI lock. Cancel a pending copy or copy something else without a late result overwriting the clipboard.
- Reopen to the same search and selection during the five-minute unlock window. Use **⌘R** to pick up changes from the provider or **⌘L** to clear the local session.
- Load up to four Proton Pass vaults concurrently and sort the index once per load. When the CLI has no session lock, the in-memory index can resume for up to 30 minutes after a fresh Mac unlock and provider identity check. The index contains login metadata only.
- Choose your provider and login-item preference in the smaller Settings window. The new app icon uses stacked cards and a keyhole.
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
