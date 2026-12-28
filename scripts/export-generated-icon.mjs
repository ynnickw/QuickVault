import sharp from "sharp";
import { mkdir, mkdtemp, copyFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const source = process.argv[2] ?? join(root, "docs/icon-generation/quickvault-v2.png");
const output = join(root, "Resources/QuickVault.png");
const info = await sharp(source).metadata();
if (!info.hasAlpha || info.width !== info.height) throw new Error("Expected square artwork with transparency.");
await sharp(source).resize(1024, 1024).png().toFile(output);
await copyFile(output, join(root, "docs/quickvault-icon.png"));

const working = await mkdtemp(join(tmpdir(), "quickvault-icon-"));
try {
  const icons = join(working, "QuickVault.iconset");
  await mkdir(icons);
  for (const [name, px] of [
    ["16x16",16],["16x16@2x",32],["32x32",32],["32x32@2x",64],
    ["128x128",128],["128x128@2x",256],["256x256",256],
    ["256x256@2x",512],["512x512",512],["512x512@2x",1024]
  ]) {
    await sharp(output).resize(px, px).png().toFile(join(icons,`icon_${name}.png`));
  }
  execFileSync("/usr/bin/iconutil", ["-c", "icns", icons, "-o", join(root, "Resources/QuickVault.icns")], {stdio:"inherit"});
} finally { await rm(working,{recursive:true,force:true}); }
