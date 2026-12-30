// App link files for invite links (issue #328): tools/web/write_well_known.py
// writes them only once the real Apple Team ID and Android signing key exist.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, writeFileSync, existsSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const SCRIPT = new URL('../../tools/web/write_well_known.py', import.meta.url).pathname;

function run(team, fingerprint, envTeam = '') {
  const dir = mkdtempSync(join(tmpdir(), 'wk-'));
  const presets = join(dir, 'export_presets.cfg');
  writeFileSync(presets, `[preset.5.options]\napplication/app_store_team_id="${team}"\n`);
  const code = `import sys; sys.path.insert(0, ${JSON.stringify(join(SCRIPT, '..'))}); ` +
    `import write_well_known as w; w.main(${JSON.stringify(join(dir, 'site'))}, ${JSON.stringify(presets)})`;
  execFileSync('python3', ['-I', '-c', code], { env: { ...process.env, ANDROID_CERT_SHA256: fingerprint, APPLE_TEAM_ID: envTeam } });
  return join(dir, 'site', '.well-known');
}

test('the placeholder Team ID and no key write nothing', () => {
  const out = run('XORIATEAM0', '');
  assert.equal(existsSync(out), false);
});

test('a real Team ID writes the Apple file for join links', () => {
  const out = run('ABCDE12345', '');
  const aasa = JSON.parse(readFileSync(join(out, 'apple-app-site-association'), 'utf8'));
  assert.deepEqual(aasa.applinks.details[0].appIDs, ['ABCDE12345.dev.omniship.xoria']);
  assert.equal(aasa.applinks.details[0].components[0]['?'].join, '??????');
  assert.deepEqual(aasa.appclips.apps, ['ABCDE12345.dev.omniship.xoria.Clip'], 'the App Clip opens them without the app');
  assert.equal(existsSync(join(out, 'assetlinks.json')), false);
});

test('a signing key fingerprint writes the Android file', () => {
  const out = run('XORIATEAM0', 'ab'.repeat(32));
  const links = JSON.parse(readFileSync(join(out, 'assetlinks.json'), 'utf8'));
  assert.equal(links[0].target.package_name, 'dev.omniship.xoria');
  assert.equal(links[0].target.sha256_cert_fingerprints[0], Array(32).fill('AB').join(':'));
});

test('the release key and Google Play\'s app signing key both go in the Android file', () => {
  const play = Array(32).fill('CD').join(':');
  const out = run('XORIATEAM0', `${'ab'.repeat(32)}, ${play.toLowerCase()} ,${'ab'.repeat(32)}`);
  const links = JSON.parse(readFileSync(join(out, 'assetlinks.json'), 'utf8'));
  assert.deepEqual(links[0].target.sha256_cert_fingerprints, [Array(32).fill('AB').join(':'), play]);
});

test('a malformed fingerprint in the list is skipped, not written', () => {
  const out = run('XORIATEAM0', `abc, ${'ef'.repeat(32)}`);
  const links = JSON.parse(readFileSync(join(out, 'assetlinks.json'), 'utf8'));
  assert.deepEqual(links[0].target.sha256_cert_fingerprints, [Array(32).fill('EF').join(':')]);
});

test('the site lists every certificate the Android app is signed with', () => {
  const certs = readFileSync(join(SCRIPT, '../android_certs.txt'), 'utf8').split('\n').filter((l) => l && !l.startsWith('#'));
  assert.ok(certs.length >= 4, 'the upload key, and Google Play\'s three');
  for (const cert of certs) assert.match(cert, /^([0-9A-F]{2}:){31}[0-9A-F]{2}$/);
  // As pages.yml runs it, with nothing set.
  const site = mkdtempSync(join(tmpdir(), 'wk-'));
  const env = { ...process.env, ANDROID_CERT_SHA256: '', APPLE_TEAM_ID: '' };
  execFileSync('python3', [SCRIPT, site], { env, cwd: join(SCRIPT, '../../..') });
  const links = JSON.parse(readFileSync(join(site, '.well-known/assetlinks.json'), 'utf8'));
  assert.deepEqual(links[0].target.sha256_cert_fingerprints, certs);
  assert.deepEqual(links[0].relation, ['delegate_permission/common.handle_all_urls']);
});

test('the Team ID from CI wins over the placeholder in the presets', () => {
  const out = run('XORIATEAM0', '', ' fghij67890 ');
  const aasa = JSON.parse(readFileSync(join(out, 'apple-app-site-association'), 'utf8'));
  assert.deepEqual(aasa.applinks.details[0].appIDs, ['FGHIJ67890.dev.omniship.xoria']);
});
