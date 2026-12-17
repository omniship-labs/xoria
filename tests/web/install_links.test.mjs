// Tests for tools/web/install_links.mjs: Release files and the game page tag.
// Run: node --test tests/web/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { pickDownloads, addBannerTag, addAppleTag, BANNER_TAG } from '../../tools/web/install_links.mjs';

const rel = (tag, date, names, draft = false) => ({
  tag_name: tag,
  published_at: date,
  draft,
  assets: names.map((n) => ({ name: n, browser_download_url: `https://dl.test/${tag}/${n}` })),
});

test('each device gets the newest Release that has its file', () => {
  const releases = [
    rel('nightly-old', '2026-12-15T22:41:24Z', [
      'xoria-0.0.0-nightly.1-linux-x86_64.zip', 'xoria-0.0.0-nightly.1-macos.zip',
      'xoria-0.0.0-nightly.1-web.zip', 'xoria-0.0.0-nightly.1-windows-x86_64.zip',
    ]),
    rel('nightly-new', '2026-12-17T03:10:00Z', [
      'xoria-0.0.0-nightly.2-android.apk', 'xoria-0.0.0-nightly.2-macos.zip', 'xoria-0.0.0-nightly.2-ios-xcode.zip',
    ]),
    rel('draft', '2026-12-18T00:00:00Z', ['xoria-1.0.0-linux-x86_64.zip'], true),
  ];
  assert.deepEqual(pickDownloads(releases), {
    android: 'https://dl.test/nightly-new/xoria-0.0.0-nightly.2-android.apk',
    mac: 'https://dl.test/nightly-new/xoria-0.0.0-nightly.2-macos.zip',
    windows: 'https://dl.test/nightly-old/xoria-0.0.0-nightly.1-windows-x86_64.zip',
    linux: 'https://dl.test/nightly-old/xoria-0.0.0-nightly.1-linux-x86_64.zip',
  });
});

test('no Releases means empty downloads', () => {
  assert.deepEqual(pickDownloads([]), { android: '', mac: '', windows: '', linux: '' });
});

test('the banner tag goes before </body>, once', () => {
  const page = '<html><body><canvas></canvas></body></html>';
  const once = addBannerTag(page);
  assert.equal(once, `<html><body><canvas></canvas>${BANNER_TAG}\n</body></html>`);
  assert.equal(addBannerTag(once), once);
});

test("Safari's app banner tag goes in once an App Store ID is set", () => {
  const page = '<html><head><title>x</title></head><body></body></html>';
  assert.equal(addAppleTag(page, ''), page);
  const tagged = addAppleTag(page, '1234567890');
  assert.equal(tagged, '<html><head><title>x</title><meta name="apple-itunes-app" content="app-id=1234567890">\n</head><body></body></html>');
  assert.equal(addAppleTag(tagged, '1234567890'), tagged);
  assert.ok(addAppleTag(page, '12"><script>').includes('content="app-id=12"'));
});
