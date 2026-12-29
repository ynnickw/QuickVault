#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
cp -R Sources Tests Resources scripts Package.swift "$scratch/"
cd "$scratch"
./scripts/new-provider.swift ExampleVault
if ./scripts/new-provider.swift ExampleVault || ./scripts/new-provider.swift '../Escape'; then
  echo "Generator must refuse duplicate or invalid names." >&2
  exit 1
fi
touch Tests/QuickVaultTests/ExistingProviderTests.swift
if ./scripts/new-provider.swift Existing || [[ -e Sources/QuickVaultCore/ExistingProvider.swift ]]; then
  echo "Generator must preserve existing files and roll back incomplete changes." >&2
  exit 1
fi
swift test --filter 'ExampleVaultProviderTests|testEveryBuiltInProviderHasLocalArtwork'
