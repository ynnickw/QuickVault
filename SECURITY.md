# Security policy

QuickVault is an early-stage, independent local client. It has not undergone an external security audit.

## Trust boundary

QuickVault trusts macOS, the installed vendor CLI, the vendor's desktop integration and the local user account. For each adapter it validates the Apple signing chain, expected CLI identifier and vendor team identity before each invocation: `com.1password.op` / AgileBits, and `pass_cli` / Proton AG. It does not launch a shell, download or auto-update a CLI, or inherit authorization tokens from the launcher environment. A compromised user account, operating system or vendor component lies outside this boundary.

QuickVault does not persist login records or credential values. The session timer starts at unlock and defaults to five minutes. Expiry clears the search and visible results, and removes any unchanged QuickVault copy. For Proton sessions without a CLI lock, a private in-memory index of titles, vaults, identifiers and field types can remain for up to 30 minutes from loading. Reuse requires another Mac unlock and the same live CLI identity. Disabling fast reopening, locking manually, changing providers, sleeping, leaving the session and quitting discard this index.

QuickVault saves the selected provider ID, preferences, assigned shortcuts and any custom project artwork. Global shortcuts use macOS hotkey registration. The recorder receives keys only while focused in Settings. Icon filenames can reveal project names even while locked. Images remain local to the Mac.

QuickVault requests a single credential only on an explicit copy action during an authenticated session. Clicking a displayed address or handle copies text from the title, which may be outdated or differ from the live email field. Other local clipboard consumers can read copied data. Timers and advisory pasteboard markers cannot prevent a malicious local app or memory inspection. The provider may implement its own encrypted cache or activity log.

Proton account discovery and catalogue loading use live CLI identity checks. For field reads in a verified session without a CLI lock, QuickVault compares the local session file's identity and timestamps before and after the signed field request. This relies on the CLI replacing or updating that file when accounts change. A mid-read change discards the value and locks the panel. When the check is unavailable or the initial revision differs, QuickVault verifies the account through the CLI before and after the request.

Clipboard copies expire after 30 seconds by default. For an unlocked Proton CLI session with the same session file revision, an explicit repeat copy of the same field on the same login renews the timer only if QuickVault still owns the unexpired clipboard. This uses the pasteboard change count and login metadata. No second copy of the credential is retained. Refreshing logins invalidates this shortcut. Shortening a timer applies to the current session or copy. Increasing a timer applies to future sessions or copies. Locking cancels pending operations and clears the clipboard if QuickVault still owns it. It does not alter provider session state. Screen sleep, system sleep and session resignation lock the panel. The provider's own permissions and approval prompt are never suppressed.

## Reporting

Use [GitHub private vulnerability reporting](https://github.com/ynnickw/QuickVault/security/advisories/new). Include the version, environment, impact and steps to reproduce using synthetic data. Keep credentials, vault dumps, account identifiers and raw CLI output out of the report.

## Verify a download

Starting with 2.2.0, stable macOS releases carry a Developer ID Application signature and a stapled Apple notarization ticket. Download the ZIP and its matching SHA-256 file from [GitHub Releases](https://github.com/ynnickw/QuickVault/releases/latest). Run `shasum -a 256 -c` with the checksum filename in the download directory. After extraction, check the app with `spctl --assess --type execute --verbose=2 QuickVault.app`. Expect acceptance and `source=Notarized Developer ID`. Stop if a check fails. Locally compiled builds use ad hoc signing by default.
