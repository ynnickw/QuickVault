# Security policy

QuickVault is an early-stage, independent local client. It has not undergone an external security audit.

## Trust boundary

QuickVault trusts macOS, the installed vendor CLI, the vendor's desktop integration and the local user account. For each adapter it validates the Apple signing chain, expected CLI identifier and vendor team identity before each invocation: `com.1password.op` / AgileBits, and `pass_cli` / Proton AG. It does not launch a shell, download or auto-update a CLI, or inherit authorization tokens from the launcher environment. A compromised user account, operating system or vendor component lies outside this boundary.

QuickVault does not persist item metadata or credential values. Titles, vault names, domains and selected account identifiers remain in process memory until locking. A single credential is read into process memory only on an explicit copy action in an authenticated session; copied values are subject to other local clipboard consumers. Best-effort timers and advisory pasteboard markers are not protection against a malicious local app or memory inspection. The provider may implement its own encrypted cache or activity log. Only the selected provider ID is persisted as a UI preference. Proton Pass is tied to its currently authenticated CLI account; the adapter rechecks that account before and after catalogue/field requests to avoid delivering values from a changed session.

Locking invalidates ongoing operations and clears local state and companion-owned clipboard content. It does not alter provider session state. Screen sleep, system sleep and session resignation lock the panel. The provider's own permissions and approval prompt are never suppressed.

## Reporting

Report security issues using GitHub's private vulnerability reporting feature if available, rather than public issues. Do not attach real credentials, vault dumps, account identifiers or raw CLI output. Describe the version, environment, impact and expected behavior using synthetic data. We will review reports with care. For distribution, verify release hashes and prefer source builds until Developer ID signed/notarized releases are available.
