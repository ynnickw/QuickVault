# QuickVault icon generation

This project follows a concept-to-artwork-to-export workflow inspired by AppLaunchFlow's icon composer. No credential data or actual vault screenshots were provided to the image model.

1. Develop four original concepts for the product: vault drawer, stacked access panels, key plus window, and a converging panel mark.
2. Generate all four foreground artworks in one transparent 2×2 sheet using image generation. See [concepts.png](concepts.png) and [prompt.md](prompt.md).
3. Inset each crop to avoid cell seams, trim transparent margins, resize the visible artwork to a shared safe area, and center it on the square canvas.
4. Composite each mark over an independently authored dark teal macOS tile. Inspect the [preview sheet](preview.png); candidate 1 (silver vault drawer) is the shipped design, selected from the original four concepts.
5. Export the chosen 1024×1024 PNG and all Apple iconset sizes into `Resources/QuickVault.icns`. The native app header uses the same PNG. A simple system template icon is retained for readability in the macOS menu bar.

To reproduce the deterministic crop/composite/export steps from the committed original artwork on macOS:

```sh
npm ci
npm run icon:export
# Or select another candidate, 1 through 4:
npm run icon:export -- docs/icon-generation/concepts.png 1
```

Node and Sharp are optional design-time tools only. The app and its ordinary build have no Node runtime dependency.
