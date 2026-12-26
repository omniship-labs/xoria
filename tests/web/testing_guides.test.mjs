// Tests for the testing guides (site/testing/, served at /about/testing/).
// Run: node --test tests/web/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { ASSETS } from '../../tools/web/install_links.mjs';

const site = new URL('../../site/', import.meta.url);
const stacks = ['android', 'iphone', 'mac', 'windows', 'linux', 'web'];
const pages = ['testing/', ...stacks.map((s) => `testing/${s}/`)];
const read = (path) => readFileSync(new URL(path, site), 'utf8');

test('the info page and the guide list lead to every guide', () => {
  assert.match(read('index.html'), /href="testing\/"/);
  const list = read('testing/index.html');
  for (const s of stacks) assert.ok(list.includes(`href="${s}/"`), s);
});

test('every relative link and file on the guides exists', () => {
  for (const page of pages) {
    const html = read(`${page}index.html`);
    for (const [, ref] of html.matchAll(/(?:href|src)="([^"#:]+)"/g)) {
      const url = new URL(ref, new URL(page, site));
      // Above site/ is the game itself, built by the Pages deploy.
      if (!url.href.startsWith(site.href)) continue;
      const file = url.pathname.endsWith('/') ? new URL('index.html', url) : url;
      assert.ok(existsSync(fileURLToPath(file)), `${page}: ${ref}`);
    }
  }
});

test('advanced routes start folded away', () => {
  for (const s of ['android', 'iphone', 'mac', 'web']) {
    const html = read(`testing/${s}/index.html`);
    assert.match(html, /<details>\s*<summary>Advanced:/, s);
  }
  const android = read('testing/android/index.html');
  assert.ok(android.indexOf('data-download="android"') > android.indexOf('<details>'));
});

test('download buttons name files the deploy fills in', () => {
  for (const s of ['android', 'mac', 'windows', 'linux']) {
    const html = read(`testing/${s}/index.html`);
    assert.ok(s in ASSETS);
    assert.ok(html.includes(`data-download="${s}"`), s);
    assert.ok(html.includes('<script src="../../install/fill.js" defer></script>'), s);
  }
});

test('the join links on the guides match the shared link list', () => {
  const links = JSON.parse(read('install/links.json'));
  const wanted = { android: ['playGroup', 'playTest'], iphone: ['testFlight'], mac: ['testFlight'] };
  for (const [s, keys] of Object.entries(wanted)) {
    const html = read(`testing/${s}/index.html`);
    for (const k of keys) assert.ok(html.includes(`data-link="${k}" href="${links[k]}"`), `${s}: ${k}`);
  }
});

test('every support address on the site comes from the shared link list', () => {
  const { support } = JSON.parse(read('install/links.json'));
  for (const page of [...pages, '', 'privacy/']) {
    const html = read(`${page}index.html`);
    const mails = html.match(/<a [^>]*href="mailto:[^"]*"/g) || [];
    for (const a of mails) {
      assert.ok(a.includes('data-support') && a.includes(`mailto:${support}`), `${page}: ${a}`);
    }
    if (mails.length) assert.ok(html.includes('install/fill.js'), page);
  }
});

test('links that leave the site open in a new tab, but downloads do not', () => {
  for (const page of [...pages, '', 'privacy/']) {
    for (const [tag] of read(`${page}index.html`).matchAll(/<a\b[^>]*href="https?:[^>]*>/g)) {
      const away = tag.includes('target="_blank" rel="noopener"');
      assert.equal(away, !tag.includes('data-download'), `${page}: ${tag}`);
    }
  }
});
