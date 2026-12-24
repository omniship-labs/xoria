// Tests for tools/web/game_page.mjs and site/edges.js: what the deploy adds to
// the game page, and the colours the browser's bars take from the picture.
// Run: node --test tests/web/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, statSync } from 'node:fs';
import { createRequire } from 'node:module';
import { finishPage, EDGES_TAG, PREVIEW } from '../../tools/web/game_page.mjs';

const edges = createRequire(import.meta.url)('../../site/edges.js');
const PAGE = '<html><head><title>x</title></head><body><canvas></canvas></body></html>';

test('the bar colours script goes on the page once', () => {
  const page = finishPage(PAGE);
  assert.equal(page.split(EDGES_TAG).length, 2);
  assert.ok(page.indexOf(EDGES_TAG) > page.indexOf('<canvas>'));
  assert.equal(finishPage(page), page);
});

test('a page of another shape stops the deploy', () => {
  assert.throws(() => finishPage('nothing here'));
});

test('an edge is the average of its pixels, and nothing drawn has no colour', () => {
  assert.deepEqual(edges.average(new Uint8Array([10, 20, 30, 255, 30, 40, 50, 255])), [20, 30, 40]);
  assert.equal(edges.average(new Uint8Array(8)), null);
});

test('the bars only change for a colour that looks different', () => {
  assert.equal(edges.differs([100, 100, 100], [102, 101, 100]), false);
  assert.equal(edges.differs([100, 100, 100], [110, 100, 100]), true);
  assert.equal(edges.differs(null, [0, 0, 0]), true);
  assert.equal(edges.css([1, 2, 3]), 'rgb(1, 2, 3)');
});

test('phones and tablets only', () => {
  assert.ok(edges.wanted('Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X)', 'iPhone', 5));
  assert.ok(edges.wanted('Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)', 'MacIntel', 5));
  assert.ok(edges.wanted('Mozilla/5.0 (Linux; Android 16)', 'Linux armv8l', 5));
  assert.ok(!edges.wanted('Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)', 'MacIntel', 0));
});

test('the bars start in the launch screen colour', () => {
  const project = readFileSync(new URL('../../project.godot', import.meta.url), 'utf8');
  const bg = /boot_splash\/bg_color=Color\(([^)]+)\)/.exec(project)[1].split(',').slice(0, 3)
    .map((v) => Math.round(Number(v) * 255));
  const js = readFileSync(new URL('../../site/edges.js', import.meta.url), 'utf8');
  assert.ok(js.includes(`LAUNCH = [${bg.join(', ')}]`));
});

test('a link to the game shows its title, words and picture', () => {
  const page = finishPage(PAGE);
  const head = page.slice(0, page.indexOf('</head>'));
  assert.equal(page.split(PREVIEW).length, 2);
  for (const tag of ['og:title', 'og:description', 'og:image', 'twitter:card']) assert.ok(head.includes(`"${tag}"`), tag);
  assert.ok(!/og:url|canonical/.test(page), 'an invite keeps its own address');
});

test('the preview picture is in the site, at the size the page says', () => {
  const src = /og:image" content="https:\/\/xoria\.omniship\.dev\/about\/([^"]+)"/.exec(PREVIEW)[1];
  const file = new URL(`../../site/${src}`, import.meta.url);
  // WhatsApp leaves out pictures over 600 KB.
  assert.ok(statSync(file).size < 600_000);
  const jpg = readFileSync(file);
  // The start-of-frame marker (FFC0 to FFC2) holds the height, then the width.
  let i = 2;
  while (!(jpg[i] === 0xff && jpg[i + 1] >= 0xc0 && jpg[i + 1] <= 0xc2)) i += 2 + jpg.readUInt16BE(i + 2);
  assert.deepEqual([jpg.readUInt16BE(i + 7), jpg.readUInt16BE(i + 5)], [1200, 630]);
  assert.ok(PREVIEW.includes('og:image:width" content="1200"') && PREVIEW.includes('og:image:height" content="630"'));
});
