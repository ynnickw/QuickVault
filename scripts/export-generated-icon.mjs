// Design-time only: split the generated artwork sheet into four transparent
// candidates, center their visible bounds, select one, and export a macOS icon.
import sharp from "sharp";
import { mkdir, mkdtemp, copyFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const source = process.argv[2] ?? join(root, "docs/icon-generation/concepts.png");
const selected = Number(process.argv[3] ?? "2") - 1;
if (!Number.isInteger(selected) || selected < 0 || selected > 3) throw new Error("Choose candidate 1–4.");
const info = await sharp(source).metadata();
if (!info.width || !info.height || !info.hasAlpha) throw new Error("Expected a transparent artwork sheet.");
const halfW = Math.floor(info.width / 2), halfH = Math.floor(info.height / 2);
const inset = Math.round(Math.min(halfW, halfH) * 0.06);
const candidates = [];
const transparent = { r: 0, g: 0, b: 0, alpha: 0 };
for (let i = 0; i < 4; i++) {
  const quadrant = await sharp(source).extract({
    left: (i % 2) * halfW + inset, top: Math.floor(i / 2) * halfH + inset,
    width: halfW - 2 * inset, height: halfH - 2 * inset,
  }).ensureAlpha().png().toBuffer();
  // Use the same margin-removal and center-fit pattern as the icon-composer feature.
  const trimmed = await sharp(quadrant).trim({ background: "#00000000", threshold: 12 }).png().toBuffer();
  const artwork = await sharp(trimmed).resize(740, 740, { fit: "inside" }).png().toBuffer();
  const centered = await sharp({ create: { width: 1024, height: 1024, channels: 4, background: transparent } })
    .composite([{ input: artwork, gravity: "center" }]).png().toBuffer();
  candidates.push(centered);
}

// Independent app tile: transparent corners, refined deep-ocean gradient and
// restrained highlights. Only the foreground is generated artwork.
const tile = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">
  <defs>
    <linearGradient id="tile" x1="0" y1="0" x2="0.85" y2="1">
      <stop offset="0" stop-color="#26777d"/>
      <stop offset=".5" stop-color="#10474c"/>
      <stop offset="1" stop-color="#09282f"/>
    </linearGradient>
    <radialGradient id="light" cx=".25" cy=".12" r=".85">
      <stop offset="0" stop-color="#87e7d6" stop-opacity=".15"/>
      <stop offset="1" stop-color="#87e7d6" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect x="58" y="58" width="908" height="908" rx="210" fill="url(#tile)"/>
  <rect x="58" y="58" width="908" height="908" rx="210" fill="url(#light)"/>
  <rect x="60" y="60" width="904" height="904" rx="208" fill="none" stroke="#fff" stroke-opacity=".11" stroke-width="4"/>
</svg>`);
const rendered = [];
for (const candidate of candidates) {
  const png = await sharp(tile).composite([{input: candidate, gravity:"center"}]).png().toBuffer();
  rendered.push(png);
}
const output = join(root, "Resources/VaultPanel.png");
await mkdir(dirname(output), { recursive: true });
await sharp(rendered[selected]).png().toFile(output);
await copyFile(output, join(root, "docs/vaultpanel-icon.png"));

const review = join(root, "docs/icon-generation/preview.png");
const thumbnails = await Promise.all(rendered.map(buffer => sharp(buffer).resize(512, 512).png().toBuffer()));
await sharp({create:{width:1024,height:1024,channels:4,background:transparent}})
  .composite(thumbnails.map((input,i)=>({input,left:(i%2)*512,top:Math.floor(i/2)*512}))).png().toFile(review);

const working = await mkdtemp(join(tmpdir(), "vaultpanel-icon-"));
try {
  const icons = join(working, "VaultPanel.iconset");
  await mkdir(icons);
  for (const [name, px] of [
    ["16x16",16],["16x16@2x",32],["32x32",32],["32x32@2x",64],
    ["128x128",128],["128x128@2x",256],["256x256",256],
    ["256x256@2x",512],["512x512",512],["512x512@2x",1024]
  ]) {
    await sharp(output).resize(px, px).png().toFile(join(icons,`icon_${name}.png`));
  }
  execFileSync("/usr/bin/iconutil", ["-c", "icns", icons, "-o", join(root, "Resources/VaultPanel.icns")], {stdio:"inherit"});
} finally { await rm(working,{recursive:true,force:true}); }
console.log(`Selected concept ${selected+1}; exported icon PNG, ICNS, and four-concept review sheet.`);
