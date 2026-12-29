# Add a password manager

Start with a clone on macOS 14+ with Xcode 15 or later. From the root of your fork, replace `ExampleVault` with a unique Swift type name.

```sh
./scripts/new-provider.swift ExampleVault
swift test --filter ExampleVaultProviderTests
```

This adds the provider to **Settings → Providers**, draws a local placeholder badge and generates two passing tests. The sample CLI is fictional. Only the test fixture responds to commands. The app will show **Setup required** until you supply a verified integration. Run `./scripts/package.sh`, extract the ZIP in `dist` and open the new app to see it. Quit any other copy first.

## What to edit

| File | Your change |
| --- | --- |
| `Sources/QuickVaultCore/ExampleVaultProvider.swift` | Supply the descriptor, trusted vendor client and three operations below. |
| `Tests/QuickVaultTests/ExampleVaultProviderTests.swift` | Replace the sample argument lists and JSON with synthetic responses shaped like your vendor's API. |
| `Resources/Providers/examplevault.png` | Replace the monogram with permitted artwork. Credit its source and usage terms in [the notices](../THIRD_PARTY_NOTICES.md). |
| [Provider.swift](../Sources/QuickVaultCore/Provider.swift) | The generator already registered the adapter. Keep the ID stable across releases. |

### Connect in Settings

Set `name`, the vendor's HTTPS `setupURL` and brief `setupInstructions`. An optional `installCommand` and `signInCommand` produce copy buttons. Use only constant public commands. QuickVault never executes them. For desktop sign-in, supply `appBundleID` instead of a sign-in command. Keep `isInstalled` a cheap, local check. Only a user-initiated connection may start authentication.

Use [1Password](../Sources/QuickVaultCore/OnePasswordProvider.swift) for a complete example of an account-scoped CLI. Inject [SignedCommandRunner](../Sources/QuickVaultCore/CommandRunner.swift) with fixed executable paths and verify the vendor's signing chain, exact identifier and team. Keep stdout bounded, support cancellation, and turn errors into `ProviderError` without raw command output. If the vendor only offers an SDK, describe its trust model in an issue first. Avoid shell commands, runtime plugins, saved tokens and master-password prompts.

### Implement three operations

1. **`accounts()`** returns unique, stable IDs for the authenticated account choices. Never assume the first account is correct.
2. **`items(account:)`** returns login metadata only. Validate vendor IDs before passing them to the client, scope every request to the account and vault, drop duplicate rows and declare only supported fields. Never index notes, passwords or full URLs.
3. **`value(_:for:)`** fetches a single requested field after a click or shortcut. Check ownership and field support, preserve whitespace and reject empty or malformed responses. If the CLI uses an implicit active account, verify identity before and after reads and reject a change with `ProviderError.accountChanged`. See [Proton Pass](../Sources/QuickVaultCore/ProtonPassProvider.swift).

The app supplies Mac authentication, search, keyboard shortcuts, clipboard expiry and locking. Leave catalogue reuse off unless you can confirm the same live identity after a new unlock. Both `supportsCatalogueResume` and `canResumeCatalogue` must opt in.

### Open a pull request

- Test malformed data, foreign IDs, signed-out and changed accounts, missing fields, cancellation and restricted access. No real vaults, tokens, paths or account output in tests or screenshots.
- Remove the `QUICKVAULT_PROVIDER_STARTER` marker after replacing the example contract. Update the [support table](../README.md#connect-a-provider) and describe any limitations.
- Run `swift test` and `./scripts/package.sh`. Describe the vendor documentation, signature verification and what you tested manually in the PR. Use a disposable vault for manual tests.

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

Copying a displayed handle or address is a local text action. The named field buttons use the provider's saved fields. Only adapters that can verify the same live session locally should implement `canReuseClipboard(for:)`. Proton uses the verified session revision to renew an unchanged, unexpired clipboard for an explicit repeat of the same item and field.

New providers need no caching code. The optional [session cache](../Sources/QuickVaultCore/SessionCache.swift) has a separate trust boundary. With user opt-in, the Proton adapter requests active login records with the CLI’s JSON show-secrets option, checks the same verified session on both sides of loading and validates each record against the share and vault. A cold start uses a single listing per vault. A resumed catalogue stays visible while a new cache loads. Unsupported clients and restricted shares fall back to summaries. The title index never contains field values. See the [security policy](../SECURITY.md) for retention and the [session tests](../Tests/QuickVaultTests/SessionCacheTests.swift) for synthetic fixtures.

- [Official CLI installation](https://protonpass.github.io/pass-cli/get-started/installation/)
- [Official CLI source](https://github.com/protonpass/pass-cli)

The production metadata adapter was validated against the signed macOS CLI with an existing authenticated account. Automated tests use synthetic fixtures except for an optional, developer-invoked metadata-only acceptance test. No real passwords are needed or printed.
