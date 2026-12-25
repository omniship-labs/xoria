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

test('both pages sign off once with the OmniShip Labs card', () => {
  assert.equal(read('site/omniship-mark.svg'), read('assets/ui/studio/omniship-mark.svg'));
  for (const [file, up] of [['site/index.html', ''], ['site/privacy/index.html', '../']]) {
    const html = read(file);
    assert.equal(html.split('class="studio"').length, 2, `${file}: one signature per page`);
    const footer = html.match(/<footer>([\s\S]*?)<\/footer>/)[1];
    assert.match(footer, /<a class="studio" href="https:\/\/omniship\.dev\/">/, file);
    assert.ok(footer.includes(`src="${up}omniship-mark.svg"`), file);
  }
});

test('the testers thanked are the ones the game thanks, in the same order', () => {
  const list = read('game/ui/testers.gd').match(/NAMES: Array\[String\] = \[([\s\S]*?)\]/)[1];
  const names = [...list.matchAll(/"([^"]+)"/g)].map((m) => m[1]);
  assert.ok(names.length > 0);
  const section = page.match(/<section id="testers">([\s\S]*?)<\/section>/)[1];
  assert.equal(section.match(/<p class="names">([\s\S]*?)<\/p>/)[1], names.join(' · '));
});

test('the age ratings are the ones the game shows, in words and with no logos', () => {
  const list = read('game/ui/age_ratings.gd').match(/RATINGS: Array\[String\] = \[([\s\S]*?)\]/)[1];
  const ratings = [...list.matchAll(/"([^"]+)"/g)].map((m) => m[1]);
  assert.ok(ratings.length > 0);
  const shown = page.match(/<ul class="ratings"[^>]*>([\s\S]*?)<\/ul>/)[1];
  assert.deepEqual([...shown.matchAll(/<li>([^<]+)<\/li>/g)].map((m) => m[1]), ratings);
  assert.doesNotMatch(shown, /<img|<svg/, "the rating bodies' logos are their trademarks");
});
