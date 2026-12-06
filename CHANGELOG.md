# Changelog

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
