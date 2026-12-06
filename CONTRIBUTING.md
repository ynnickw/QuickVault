# Contributing

Thanks for your interest in VaultPanel. We welcome UI/accessibility improvements, bug fixes, safe provider integrations, and documentation.

- Build and run `swift test` before submitting a PR.
- No runtime dependency is preferred. Discuss new dependencies and integrations before adding them.
- Tests must use synthetic provider responses and private test pasteboards. Do not log or store secrets. Never use a real password vault in CI.
- Keep providers read-only, authenticate through supported vendor APIs/CLIs and restrict each field request to its chosen item/account.
- Register adapters at compile time; do not add an arbitrary script/command loading facility.
- Describe any changes to the security threat model in the PR. Include screenshots with synthetic data for visual changes.

For security issues, follow [SECURITY.md](SECURITY.md). See [provider architecture](docs/providers.md) for adapter guidance.
