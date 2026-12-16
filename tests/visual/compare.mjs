/**
 * Compare two folders of screenshots and write a Markdown summary.
 *
 *   node compare.mjs <base-dir> <head-dir> <out-dir> [image-base-url]
 *
 * Writes <out-dir>/summary.md, <out-dir>/images/<name>-{base,head,diff}.png
 * for every changed shot, and <out-dir>/changed.txt (the count). When
 * image-base-url is given, the summary shows the images inline from there.
 *
 * Report-only for now: the game world is animated, so small differences are
 * expected and a human reviews them. Set XORIA_VISUAL_FAIL=1 to make a change
 * above the tolerance fail the run.
 */
import { readdir, readFile, writeFile, mkdir, copyFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import pixelmatch from 'pixelmatch';
import { PNG } from 'pngjs';
import { SHOTS } from './shots.mjs';

// Share of pixels that may differ before a shot counts as changed.
const TOLERANCE = 0.005;

const [baseDir, headDir, outDir, imageBaseUrl = ''] = process.argv.slice(2);
if (!baseDir || !headDir || !outDir) {
  console.error('usage: node compare.mjs <base-dir> <head-dir> <out-dir> [image-base-url]');
  process.exit(2);
}

const listPngs = async (dir) => (existsSync(dir) ? (await readdir(dir)).filter((f) => f.endsWith('.png')).sort() : []);
const readPng = async (path) => PNG.sync.read(await readFile(path));
const about = (file) => {
  const stem = file.replace(/\.png$/, '');
  const shot = SHOTS.find((s) => stem.endsWith(`-${s.name}`));
  return shot ? shot.about : '';
};
const img = (name, alt) => (imageBaseUrl ? `<img src="${imageBaseUrl}/${name}" alt="${alt}" width="260">` : '');

await mkdir(join(outDir, 'images'), { recursive: true });
const baseFiles = await listPngs(baseDir);
const headFiles = await listPngs(headDir);
const rows = [];
let changed = 0;

for (const file of headFiles) {
  const stem = file.replace(/\.png$/, '');
  if (!baseFiles.includes(file)) {
    await copyFile(join(headDir, file), join(outDir, 'images', `${stem}-head.png`));
    rows.push(`| 🆕 ${stem} | ${about(file)} | new | ${img(`${stem}-head.png`, 'head')} |`);
    continue;
  }
  const a = await readPng(join(baseDir, file));
  const b = await readPng(join(headDir, file));
  let ratio = 1;
  let diff = null;
  if (a.width === b.width && a.height === b.height) {
    diff = new PNG({ width: a.width, height: a.height });
    const pixels = pixelmatch(a.data, b.data, diff.data, a.width, a.height, { threshold: 0.2 });
    ratio = pixels / (a.width * a.height);
  }
  if (ratio <= TOLERANCE) {
    rows.push(`| ✅ ${stem} | ${about(file)} | ${(ratio * 100).toFixed(2)}% | |`);
    continue;
  }
  changed += 1;
  await copyFile(join(baseDir, file), join(outDir, 'images', `${stem}-base.png`));
  await copyFile(join(headDir, file), join(outDir, 'images', `${stem}-head.png`));
  if (diff) await writeFile(join(outDir, 'images', `${stem}-diff.png`), PNG.sync.write(diff));
  const pics = imageBaseUrl
    ? `${img(`${stem}-base.png`, 'base')} ${img(`${stem}-head.png`, 'head')} ${diff ? img(`${stem}-diff.png`, 'diff') : ''}`
    : '';
  const size = diff ? `${(ratio * 100).toFixed(2)}%` : 'size changed';
  rows.push(`| 🟠 ${stem} | ${about(file)} | ${size} | ${pics} |`);
}
for (const file of baseFiles.filter((f) => !headFiles.includes(f))) {
  rows.push(`| ➖ ${file.replace(/\.png$/, '')} | ${about(file)} | removed | |`);
}

const lines = [];
if (!headFiles.length) {
  lines.push('_No screenshots from this pull request; see the capture (head, …) jobs._');
} else {
  if (!baseFiles.length) lines.push('_No base screenshots to compare against (the base commit has no web build yet), so every shot is new._', '');
  lines.push('| Shot | Screen | Pixels changed | Base · Head · Diff |', '| --- | --- | --- | --- |', ...rows);
}
await writeFile(join(outDir, 'summary.md'), lines.join('\n') + '\n');
await writeFile(join(outDir, 'changed.txt'), String(changed));
console.log(lines.join('\n'));
if (changed && process.env.XORIA_VISUAL_FAIL === '1') process.exit(1);
