// Tests that the info page (site/, served at /about/) shows the name the way the
// Brand tab sets it: the flat light wordmark, not plain text.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (path) => readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8');
const page = read('site/index.html');

test('the heading is the wordmark image, named for screen readers', () => {
  const h1 = page.match(/<h1>([\s\S]*?)<\/h1>/);
  assert.ok(h1, 'the page has a heading');
  assert.match(h1[1], /<img class="wordmark" src="wordmark\.svg" alt="Xoria: Ultimate Tic Tac Toe"/);
  assert.doesNotMatch(page, /class="tag"/, 'the tagline is part of the wordmark, not a separate line');
});

test("the site's wordmark is the generated flat light logo, unchanged", () => {
  assert.equal(read('site/wordmark.svg'), read('assets/ui/logo/wordmark-on-light.svg'));
});

test("the site's mark is the generated app icon, unchanged", () => {
  assert.equal(read('site/mark.svg'), read('assets/ui/logo/icon.svg'));
});

test('Xoria is written with a capital X in the page text', () => {
  const text = page.replace(/<[^>]+>/g, ' ');
  assert.doesNotMatch(text, /\bxoria\b(?!\.omniship)/, 'lower-case xoria only in the address');
});

test('every page ends with the shared footer, which signs off once', () => {
  assert.equal(read('site/omniship-mark.svg'), read('assets/ui/studio/omniship-mark.svg'));
  const guides = ['', 'android/', 'iphone/', 'mac/', 'windows/', 'linux/', 'web/'].map((s) => `site/testing/${s}index.html`);
  for (const file of ['site/index.html', 'site/privacy/index.html', ...guides]) {
    const html = read(file);
    assert.equal(html.split('<xoria-footer>').length, 2, `${file}: one footer per page`);
    assert.match(html, /<xoria-footer><a href="https:\/\/omniship\.dev\/" target="_blank" rel="noopener">/, file);
    for (const script of ['byline', 'frame']) {
      assert.match(html, new RegExp(`<script src="(\\.\\./)*install/${script}\\.js" defer></script>`), file);
    }
    if (file !== 'site/index.html') assert.equal(html.split('<xoria-header>').length, 2, `${file}: one header per page`);
  }
  assert.match(read('site/install/frame.js'), /createElement\('omniship-byline'\)/);
  assert.match(read('site/install/byline.js'), /omniship-mark\.svg/);
});

test('the testers thanked are the ones the game thanks, in the same order', () => {
  const list = read('game/ui/testers.gd').match(/NAMES: Array\[String\] = \[([\s\S]*?)\]/)[1];
  const names = [...list.matchAll(/"([^"]+)"/g)].map((m) => m[1]);
  assert.ok(names.length > 0);
  const section = page.match(/<section id="testers">([\s\S]*?)<\/section>/)[1];
  assert.equal(section.match(/<p class="names">([\s\S]*?)<\/p>/)[1], names.join(' · '));
});
