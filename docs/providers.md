# Provider architecture

```text
NSStatusItem / SwiftUI popover
          │
   VaultModel + LocalAuthentication + ExpiringClipboard
          │
   PasswordProvider (metadata / individual field)
          │
   ProviderRegistry
          │
   OnePasswordProvider ── signed official op CLI ── 1Password
   ProtonPassProvider ── signed official pass-cli ── Proton Pass
```

- **QuickVaultCore** contains provider contracts, type-safe metadata, in-memory search, and a cancellable, bounded signed-process runner.
- **QuickVaultUI** owns device authentication, session state, clipboard lifetime, search and the native panel. It knows nothing about CLI argument layouts.
- **QuickVault** is the AppKit application entry point. It registers reviewed providers and handles system sleep/popup focus transitions.

## Adding another provider

Implement the `PasswordProvider` protocol with a stable descriptor; explicitly scoped accounts; metadata-only items; and a single-value read method. Add a reviewed, locally bundled official provider logo (include provenance and trademark terms). Register the adapter in the application and add contract tests for authentication errors, ID scoping, metadata-only reads, and cancellation. Never pass user-entered search strings as shell instructions, and never index secret values. Don't load executable plugins or ask for provider master credentials. UI search and authentication should not need provider-specific changes. Provider selection is owned by the separate Settings window; the quick-access popup uses the selected provider only.

## 1Password adapter

This implementation uses documented 1Password CLI commands with desktop app authentication. The account and vault/item identifiers are validated, and untrusted/foreign IDs are rejected. Only Login and Password categories are exposed; account-scoped list output is decoded to title, vault, favorite and website domains, dropping other attributes. Password and username are requested individually only when chosen in the authenticated UI.

The official CLI is expected on standard Homebrew/macOS install paths. The signature requirement was checked against the genuine macOS CLI v2.43.0 package. Documentation:
- [Desktop app integration](https://developer.1password.com/docs/cli/app-integration/)
- [Item commands](https://developer.1password.com/docs/cli/reference/management-commands/item/)
- [Secret references](https://www.1password.dev/cli/secret-references)
- [Read command](https://www.1password.dev/cli/reference/commands/read)

The fixture suite covers command shapes and response decoding with synthetic values. An actual signed-in 1Password account will be required for live integration acceptance.


## Proton Pass adapter

Uses the active session of the official `pass-cli`. The user authenticates or unlocks the CLI separately; QuickVault does not prompt for or store the provider password, token or session lock code. It verifies the installed official binary's signing chain, identifier and Proton AG team identity. No desktop-app connection is needed.

The adapter checks the current account ID before and after loading the catalogue. It lists active login summaries with up to four vault requests in flight. Share and item IDs are scoped to the returned vault and validated. The index excludes website URLs and individual fields. A field copy requests only the selected value and retains exact whitespace.

For an unlocked CLI session without a session lock, account discovery records the identity and timestamps of the default session file if unchanged across the signed info request. A matching revision before and after a field read allows a single CLI call. A change during that call discards the result. Locked sessions, unavailable file metadata and revisions that differ before a read use live account checks on both sides of the request. This optimization depends on the CLI's on-disk session layout. Check this behavior when upgrading the CLI. QuickVault never opens the session file.

Copying an address printed in the title is a separate local text action. The provider's email field is always fetched live when explicitly requested.

- [Official CLI installation](https://protonpass.github.io/pass-cli/get-started/installation/)
- [Official CLI source](https://github.com/protonpass/pass-cli)

The production metadata adapter was validated against the signed macOS CLI with an existing authenticated account. Automated tests use synthetic fixtures except for an optional, developer-invoked metadata-only acceptance test. No real passwords are needed or printed.
