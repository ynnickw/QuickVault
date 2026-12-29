#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
QUICKVAULT_DEMO=1 QUICKVAULT_PREVIEW_DIR="$work" swift test --filter testRenderNativePanelsIfRequested
swift scripts/demo.swift "$work"
mkdir -p docs/screenshots
for name in locked search light detail onepassword providers settings shortcuts security; do
  cp "$work/$name.png" "docs/screenshots/$name.png"
done
cp "$work/demo.gif" docs/demo.gif
