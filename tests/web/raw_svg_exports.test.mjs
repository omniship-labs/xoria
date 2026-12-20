// An SVG the game reads as text (FileAccess.get_file_as_string, then
// Image.load_svg_from_string, to draw it sharp at any size) must be exported
// as the file itself: its .import says importer="keep". Imported as a
// texture, only the texture reaches an export, the read finds nothing, and
// the screen that builds it fails while the game starts, so the web game
// never finishes loading (the About wordmark, 20 Dec).
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

const root = new URL('../../', import.meta.url).pathname;

function scripts(dir) {
  const out = [];
  for (const name of readdirSync(join(root, dir))) {
    const path = join(dir, name);
    if (statSync(join(root, path)).isDirectory()) out.push(...scripts(path));
    else if (name.endsWith('.gd')) out.push(path);
  }
  return out;
}

// res:// SVG paths in scripts that read files as text, leaving out those the
// script loads as resources (preload or load), which are textures.
function rawSvgReads() {
  const found = [];
  for (const dir of ['game', 'core', 'net']) {
    for (const script of scripts(dir)) {
      const text = readFileSync(join(root, script), 'utf8');
      if (!text.includes('get_file_as_string(')) continue;
      for (const m of text.matchAll(/((?:pre)?load\(\s*)?"res:\/\/([^"]+\.svg)"/g)) {
        if (!m[1]) found.push({ script, svg: m[2] });
      }
    }
  }
  return found;
}

test('the game reads the wordmarks as text', () => {
  const svgs = rawSvgReads().map((r) => r.svg);
  assert.ok(svgs.includes('assets/ui/logo/title-wordmark.svg'), 'the title logo');
  assert.ok(svgs.includes('assets/ui/logo/wordmark-name-on-dark.svg'), 'the About wordmark');
});

test('every SVG the game reads as text is exported as the file itself', () => {
  for (const { script, svg } of rawSvgReads()) {
    const imp = join(root, `${svg}.import`);
    assert.ok(existsSync(join(root, svg)), `${svg} (read by ${script}) exists`);
    assert.ok(existsSync(imp), `${svg} has an .import file`);
    assert.match(readFileSync(imp, 'utf8'), /^importer="keep"$/m,
      `${svg} (read by ${script}) must be kept as a file in exports, not imported as a texture`);
  }
});
