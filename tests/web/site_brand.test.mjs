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

test('every page signs off once with the shared OmniShip Labs byline', () => {
  assert.equal(read('site/omniship-mark.svg'), read('assets/ui/studio/omniship-mark.svg'));
  const guides = ['', 'android/', 'iphone/', 'mac/', 'windows/', 'linux/', 'web/'].map((s) => `site/testing/${s}index.html`);
  for (const file of ['site/index.html', 'site/privacy/index.html', ...guides]) {
    const html = read(file);
    assert.equal(html.split('<omniship-byline>').length, 2, `${file}: one signature per page`);
    const footer = html.match(/<footer>([\s\S]*?)<\/footer>/)[1];
    assert.match(footer, /<omniship-byline><a href="https:\/\/omniship\.dev\/" target="_blank" rel="noopener">/, file);
    assert.match(html, /<script src="(\.\.\/)*install\/byline\.js" defer><\/script>/, file);
  }
  assert.match(read('site/install/byline.js'), /omniship-mark\.svg/);
});

test('the testers thanked are the ones the game thanks, in the same order', () => {
  const list = read('game/ui/testers.gd').match(/NAMES: Array\[String\] = \[([\s\S]*?)\]/)[1];
  const names = [...list.matchAll(/"([^"]+)"/g)].map((m) => m[1]);
  assert.ok(names.length > 0);
  const section = page.match(/<section id="testers">([\s\S]*?)<\/section>/)[1];
  assert.equal(section.match(/<p class="names">([\s\S]*?)<\/p>/)[1], names.join(' · '));
});
