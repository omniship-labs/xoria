// Tests for site/install/banner.js: which device, and what it is offered.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';

const require = createRequire(import.meta.url);
const banner = require('../../site/install/banner.js');
const shipped = JSON.parse(readFileSync(new URL('../../site/install/links.json', import.meta.url)));
// The same list with no store or test link filled in.
const links = { ...shipped, testFlight: '' };

const UA = {
  android: 'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36',
  iphone: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Mobile/15E148 Safari/604.1',
  ipadDesktop: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15',
  mac: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36',
  windows: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36',
  linux: 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36',
  chromebook: 'Mozilla/5.0 (X11; CrOS x86_64 14541.0.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36',
};

const withDownloads = {
  ...links,
  downloads: {
    android: 'https://example.test/xoria-android.apk',
    mac: 'https://example.test/xoria-macos.zip',
    windows: 'https://example.test/xoria-windows-x86_64.zip',
    linux: 'https://example.test/xoria-linux-x86_64.zip',
  },
};

test('picks the device from what the browser reports', () => {
  assert.equal(banner.pickDevice(UA.android, 'Linux armv8l', 5), 'android');
  assert.equal(banner.pickDevice(UA.iphone, 'iPhone', 5), 'ios');
  assert.equal(banner.pickDevice(UA.ipadDesktop, 'MacIntel', 5), 'ios');
  assert.equal(banner.pickDevice(UA.mac, 'MacIntel', 0), 'mac');
  assert.equal(banner.pickDevice(UA.windows, 'Win32', 0), 'windows');
  assert.equal(banner.pickDevice(UA.linux, 'Linux x86_64', 0), 'linux');
  assert.equal(banner.pickDevice(UA.chromebook, 'Linux x86_64', 0), 'other');
  assert.equal(banner.pickDevice('', '', 0), 'other');
});

test('an iPad that reports itself as a Mac is named iPad', () => {
  assert.equal(banner.isIpad(UA.ipadDesktop, 'MacIntel', 5), true);
  assert.equal(banner.isIpad(UA.mac, 'MacIntel', 0), false);
  assert.equal(banner.isIpad(UA.iphone, 'iPhone', 5), false);
  // An iPhone asked for the desktop site sends the same words as an iPad.
  assert.equal(banner.isIpad(UA.ipadDesktop, 'MacIntel', 5, 393), false);
  assert.equal(banner.isIpad(UA.ipadDesktop, 'MacIntel', 5, 626), false);
  assert.equal(banner.isIpad(UA.ipadDesktop, 'MacIntel', 5, 744), true);
});

test('the committed link list keeps the phone app ID and empty downloads', () => {
  assert.equal(links.appId, 'dev.omniship.xoria');
  for (const k of ['android', 'mac', 'windows', 'linux']) assert.equal(links.downloads[k], '');
});

test('no download and no store means no banner', () => {
  for (const d of ['android', 'ios', 'mac', 'windows', 'linux']) assert.equal(banner.offerFor(d, { ...links, playGuide: '' }), null, d);
});

test('each device gets its own download', () => {
  const android = banner.offerFor('android', { ...withDownloads, playGuide: '/about/testing/android/' });
  assert.deepEqual(android.actions, [{ label: 'Join', href: '/about/testing/android/' }]);
  assert.equal(android.title, 'Xoria for Android');
  // A file is never offered to Android, even if one is listed.
  assert.equal(banner.offerFor('android', { ...withDownloads, playGuide: '' }), null);
  assert.equal(banner.offerFor('mac', withDownloads).actions[0].href, withDownloads.downloads.mac);
  assert.equal(banner.offerFor('mac', withDownloads).actions[0].label, 'Download');
  assert.equal(banner.offerFor('windows', withDownloads).actions[0].href, withDownloads.downloads.windows);
  assert.equal(banner.offerFor('linux', withDownloads).actions[0].href, withDownloads.downloads.linux);
  assert.equal(banner.offerFor('ios', withDownloads), null, 'iPhone has no download');
});

test('the shipped list offers iPhone and iPad the public test', () => {
  assert.match(shipped.testFlight, /^https:\/\/testflight\.apple\.com\/join\/\w+$/);
  assert.equal(banner.offerFor('ios', shipped).actions[0].href, shipped.testFlight);
});

test('iPhone and iPad: test link first, then the App Store', () => {
  const test = { ...links, testFlight: 'https://testflight.apple.com/join/ABC123' };
  const offer = banner.offerFor('ios', test);
  assert.equal(offer.title, 'Xoria for iPhone');
  assert.equal(offer.line, 'Be among the first');
  assert.deepEqual(offer.actions, [{ label: 'Join', href: test.testFlight }]);
  assert.equal(banner.offerFor('ios', test, { ipad: true }).title, 'Xoria for iPad');
  const live = { ...test, appStoreId: '1234567890' };
  assert.equal(banner.offerFor('ios', live).actions[0].href, 'https://apps.apple.com/app/id1234567890');
});

test('store listings replace the downloads once set', () => {
  const live = { ...withDownloads, playStore: true, microsoftStoreId: '9NXORIA', macAppStore: 'https://apps.apple.com/app/id1' };
  assert.equal(banner.offerFor('android', live).actions[0].href, 'https://play.google.com/store/apps/details?id=dev.omniship.xoria');
  assert.equal(banner.offerFor('windows', live).actions[0].href, 'https://apps.microsoft.com/detail/9NXORIA');
  assert.equal(banner.offerFor('mac', live).actions[0].href, 'https://apps.apple.com/app/id1');
  assert.equal(banner.offerFor('linux', live).actions[0].href, withDownloads.downloads.linux);
});

test('other devices get every choice there is', () => {
  const today = banner.offerFor('other', withDownloads);
  assert.equal(today.title, 'Get the Xoria app');
  assert.deepEqual(today.actions.map((a) => a.label), ['Android', 'Computers']);
  const live = { ...withDownloads, appStoreId: '1', playStore: true, microsoftStoreId: '9N' };
  const all = banner.offerFor('other', live).actions;
  assert.deepEqual(all.map((a) => a.label), ['App Store', 'Google Play', 'Microsoft', 'Mac, Linux']);
  assert.deepEqual(all.map((a) => !!a.badge), [true, true, true, false]);
  assert.equal(banner.offerFor('other', { downloads: {} }), null);
});

test('stays away when closed, inside the app, or asked by the address', () => {
  assert.equal(banner.shouldHide({ closed: false, standalone: false, search: '' }), false);
  assert.equal(banner.shouldHide({ closed: true, standalone: false, search: '' }), true);
  assert.equal(banner.shouldHide({ closed: false, standalone: true, search: '' }), true);
  assert.equal(banner.shouldHide({ closed: false, standalone: false, search: '?noapp' }), true);
  assert.equal(banner.shouldHide({ closed: false, standalone: false, search: '?log=1&noapp=1' }), true);
  assert.equal(banner.shouldHide({ closed: false, standalone: false, search: '?noapple' }), false);
});

test("with an App Store listing, Safari's own banner takes over", () => {
  const live = { ...links, appStoreId: '1234567890' };
  assert.equal(banner.offerFor('ios', live, { safari: true }), null);
  assert.equal(banner.offerFor('ios', live, { safari: false }).actions[0].href, 'https://apps.apple.com/app/id1234567890');
  assert.equal(banner.isSafari(UA.iphone), true);
  assert.equal(banner.isSafari(UA.iphone.replace('Version/18.2', 'CriOS/131.0')), false);
  assert.equal(banner.isSafari(UA.mac), false);
  assert.equal(banner.isSafari(UA.android), false);
});

test('buttons that leave the site open in a new tab; downloads and our own pages do not', () => {
  assert.equal(banner.opensAway('https://testflight.apple.com/join/ABC123'), true);
  assert.equal(banner.opensAway('https://github.com/omniship-labs/xoria/releases'), true);
  assert.equal(banner.opensAway('https://github.com/omniship-labs/xoria/releases/download/v1/x.zip'), false);
  assert.equal(banner.opensAway('/about/testing/android/'), false);
});

test('an invite offers the app to someone who has it, on computers and Android', () => {
  const invite = banner.inviteIn('?join=KQ7RMP&from=Sunny%20Cloud');
  assert.deepEqual(invite, { join: 'KQ7RMP', query: 'join=KQ7RMP&from=Sunny%20Cloud' });
  for (const d of ['mac', 'windows', 'linux']) {
    const offer = banner.withInvite(banner.offerFor(d, withDownloads), d, withDownloads, invite);
    assert.equal(offer.actions[0].href, 'xoria://invite?join=KQ7RMP&from=Sunny%20Cloud', d);
    assert.equal(offer.actions[1].href, withDownloads.downloads[d], 'and the download beside it');
    assert.equal(banner.withInvite(null, d, withDownloads, invite).actions.length, 1, 'without one too');
  }
  const android = banner.withInvite(null, 'android', links, invite).actions[0].href;
  assert.equal(android, 'intent://xoria.omniship.dev/?join=KQ7RMP&from=Sunny%20Cloud#Intent;scheme=https;package=dev.omniship.xoria;end');
  // On iPhone and iPad the link itself opens the app.
  assert.equal(banner.withInvite(null, 'ios', links, invite), null);
  const plain = banner.offerFor('mac', withDownloads);
  assert.equal(banner.withInvite(plain, 'mac', withDownloads, null), plain, 'no invite, no change');
});

test('only a real invite counts, and nothing else gets into the link', () => {
  for (const search of ['', '?log', '?join=', '?join=ABC', '?join=KQ7RMP9', '?xjoin=KQ7RMP', '?join=KQ7R%22']) {
    assert.equal(banner.inviteIn(search), null, search);
  }
  assert.equal(banner.inviteIn('?log&join=KQ7RMP').query, 'join=KQ7RMP');
  const odd = banner.inviteIn('?join=KQ7RMP&from=a;end%23Intent"<b>+c').query;
  assert.equal(odd, 'join=KQ7RMP&from=a%3Bend%23Intent%22%3Cb%3E%20c');
  assert.equal(banner.inviteIn('?join=KQ7RMP&from=%E0%A4%A').query, 'join=KQ7RMP&from=');
});
