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

- **QuickVaultCore** contains the provider registry, provider contracts, type-safe metadata, in-memory search, and a cancellable, bounded signed-process runner.
- **QuickVaultUI** owns device authentication, session state, clipboard lifetime, search and the native panel. It knows nothing about CLI argument layouts.
- **QuickVault** is the AppKit application entry point. It starts the built-in registry and handles system sleep and panel focus.

## Adding another provider

1. Implement `PasswordProvider` in `Sources/QuickVaultCore`. Give its descriptor a unique, stable ID. QuickVault saves that ID as the user's selection and uses it to find the logo.
2. Add the official square PNG as `Resources/Providers/<id>.png` and record its source and trademark terms in `THIRD_PARTY_NOTICES.md`. To use another file name, set `logoResource` to the file stem. The packager copies all provider PNGs and checks them after extraction.
3. Add the adapter instance to [ProviderRegistry.builtIn](../Sources/QuickVaultCore/Provider.swift). The first installed adapter is the default when there is no saved choice. Settings, setup guides, search and unlock use the registry automatically. Only Settings can change the active manager.
4. Run `swift test` and `./scripts/package.sh`. Every registered provider needs readable artwork. Use synthetic tests to cover account scoping, metadata-only listing, missing fields, cancellation and authentication errors.

A minimal descriptor looks like this.

```swift
let descriptor = ProviderDescriptor(
    id: "example",
    name: "Example",
    setupURL: URL(string: "https://example.invalid/setup")!,
    setupInstructions: "Install the official CLI and sign in."
)
```

This example uses `Resources/Providers/example.png`. Set `appBundleID` for a companion Mac app. Without one, the panel links to the setup guide. The UI uses a key symbol if a local image is unavailable.

Keep installation checks local and inexpensive. Scope each item to its account and request only the field chosen by the user. Never pass search text to a shell, index secrets, load executable plugins or collect a provider master password.

Login list reuse is off for new adapters. Only set `supportsCatalogueResume` if the adapter can verify the live account after a fresh Mac unlock. Individual sessions must also report `canResumeCatalogue` before QuickVault retains a list across a timeout.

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
