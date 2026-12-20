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
