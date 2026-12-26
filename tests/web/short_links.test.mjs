// The short addresses /r and /n the Pages deploy puts on the site.
// Run: node --test tests/web/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';

const root = new URL('../../', import.meta.url);
const read = (path) => readFileSync(new URL(path, root), 'utf8');

test('each short address leads to its game and keeps the invite code', () => {
  for (const [name, target] of [['r', '../'], ['n', '../latest/']]) {
    const html = read(`tools/web/short_links/${name}/index.html`);
    let to = '';
    runInNewContext(html.match(/<script>(.*)<\/script>/)[1], {
      location: { search: '?join=KQ7RMP', hash: '', replace: (url) => { to = url; } },
    });
    assert.equal(to, `${target}?join=KQ7RMP`);
    assert.ok(html.includes(`url=${target}"`));
  }
});

test('the deploy puts them at the root of the site', () => {
  assert.ok(read('.github/workflows/pages.yml').includes('cp -r tools/web/short_links/. _site/'));
});
