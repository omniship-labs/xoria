// Tests that the game's title wordmark draws the X and O as the cross and ring, like
// the other logo files, and that the band behind its tagline (game/ui/logo.gd) still
// sits under the tagline.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (path) => readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8');
const title = read('assets/ui/logo/title-wordmark.svg');

test('the title wordmark draws the X as the cross and the O as the ring', () => {
  assert.match(title, /<path d="M[^"]+" stroke="#55c8ff" [^>]*stroke-linecap="round" fill="none"\/>/);
  assert.match(title, /<circle [^>]*stroke="#ffa04d" [^>]*fill="none"\/>/);
  assert.doesNotMatch(title, /fill="#55c8ff"/, 'no X letter in the cross colour');
  assert.doesNotMatch(title, /fill="#ffa04d"/, 'no O letter in the ring colour');
});

test('every logo file draws the marks, never the letters', () => {
  for (const f of ['wordmark-on-light', 'wordmark-on-dark', 'wordmark-name-on-light', 'wordmark-name-on-dark']) {
    const svg = read(`assets/ui/logo/${f}.svg`);
    assert.match(svg, /<circle /, f);
  }
});

test('the title tagline is set in the same lettering as the other wordmarks', () => {
  // The same letters at the same spacing give the same outline once scaled, so the
  // first letter's width over its height matches. Almendra's narrower U does not.
  const shape = (svg) => {
    const d = [...svg.matchAll(/<path transform="translate\([^)]*\)" fill="[^"]*" fill-opacity="[^"]*" d="([^"]+)"/g)].at(-1)[1];
    const letters = d.split(/(?=M)/).slice(0, 3).join('');
    const n = letters.match(/-?\d+(\.\d+)?/g).map(Number);
    return { d, n };
  };
  const a = shape(title), b = shape(read('assets/ui/logo/wordmark-on-light.svg'));
  assert.equal(a.n.length, b.n.length, 'same outline points');
  const k = a.n[0] / b.n[0];
  assert.ok(a.n.every((v, i) => Math.abs(v - b.n[i] * k) < 0.1), 'same outline, scaled');
});

test('the tagline band in logo.gd is centred under the tagline', () => {
  const width = Number(title.match(/viewBox="0 0 (\S+) /)[1]);
  const tagX = Number(title.match(/translate\(([\d.]+) [\d.]+\)" fill="#fff8ee" fill-opacity/)[1]);
  const band = read('game/ui/logo.gd').match(/const BAND := Rect2\(([\d.]+), [\d.]+, ([\d.]+), [\d.]+\)/);
  const [x, w] = [Number(band[1]), Number(band[2])];
  assert.ok(x < tagX, 'the band starts before the tagline');
  assert.ok(Math.abs((x + w / 2) - width / 2) < 2, 'the band is centred in the art');
});
