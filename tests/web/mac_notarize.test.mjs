// The Mac download on the Releases page: the mac-notarize action signs it with
// Developer ID and has Apple notarize it, with secret names shared across
// omniship-labs projects, and nightly and stable publish the signed zip only
// when that worked.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const root = new URL('../../', import.meta.url).pathname;
const ENTITLEMENTS = join(root, 'tools/ci/developer_id_entitlements.py');
const SCRIPT = join(root, 'tools/ci/macos_developer_id.sh');
const read = (path) => readFileSync(join(root, path), 'utf8');

// The text of one top-level job (two-space indent) in a workflow file.
function job(text, name) {
  const start = text.indexOf(`\n  ${name}:\n`);
  assert.notEqual(start, -1, `job ${name} not found`);
  const rest = text.slice(start + 1);
  const next = rest.slice(1).search(/\n {2}[a-z][\w-]*:\n/);
  return next === -1 ? rest : rest.slice(0, next + 1);
}

// An app whose program carries an ad-hoc signature's entitlements blob.
function app(entitlementKeys) {
  const dir = mkdtempSync(join(tmpdir(), 'devid-'));
  const contents = join(dir, 'Some Game.app', 'Contents');
  mkdirSync(join(contents, 'MacOS'), { recursive: true });
  writeFileSync(join(contents, 'Info.plist'),
    '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>' +
    '<key>CFBundleExecutable</key><string>Some Game</string></dict></plist>\n');
  const parts = [Buffer.from([0xca, 0xfe, 0xba, 0xbe, 0, 0, 0, 0]), Buffer.from('junk')];
  if (entitlementKeys) {
    const body = entitlementKeys.map((k) => `<key>${k}</key><true/>`).join('');
    const xml = Buffer.from(`<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict>${body}</dict></plist>\n`);
    const head = Buffer.alloc(8);
    head.writeUInt32BE(0xfade7171, 0);
    head.writeUInt32BE(8 + xml.length, 4);
    parts.push(head, xml);
  }
  writeFileSync(join(contents, 'MacOS', 'Some Game'), Buffer.concat(parts));
  return dir;
}

function entitlementsOf(dir) {
  const out = join(dir, 'out.plist');
  execFileSync('python3', [ENTITLEMENTS, dir, out]);
  return readFileSync(out, 'utf8');
}

test('the Developer ID signature keeps the export\'s entitlements but not the debugger one', () => {
  const plist = entitlementsOf(app([
    'com.apple.security.cs.allow-jit',
    'com.apple.security.device.audio-input',
    'com.apple.security.get-task-allow',
    'com.apple.security.app-sandbox',
    'com.apple.application-identifier',
  ]));
  assert.ok(plist.includes('com.apple.security.cs.allow-jit'));
  assert.ok(plist.includes('com.apple.security.device.audio-input'));
  for (const gone of ['get-task-allow', 'app-sandbox', 'application-identifier']) {
    assert.ok(!plist.includes(gone), `drops ${gone}`);
  }
});

test('an app with no entitlements is signed with none', () => {
  const plist = entitlementsOf(app(null));
  assert.ok(/<dict\s*\/>|<dict>\s*<\/dict>/.test(plist), plist);
});

test('the entitlements helper takes the .app itself and refuses bad arguments', () => {
  const dir = app(['com.apple.security.cs.allow-jit']);
  const out = join(dir, 'out.plist');
  execFileSync('python3', [ENTITLEMENTS, join(dir, 'Some Game.app'), out]);
  assert.ok(readFileSync(out, 'utf8').includes('allow-jit'));
  assert.equal(spawnSync('python3', [ENTITLEMENTS]).status, 2);
  const empty = mkdtempSync(join(tmpdir(), 'devid-'));
  assert.notEqual(spawnSync('python3', [ENTITLEMENTS, empty, join(empty, 'o.plist')]).status, 0);
});

test('the signing script parses and refuses unknown commands', () => {
  assert.equal(spawnSync('bash', ['-n', SCRIPT]).status, 0);
  for (const args of [[], ['ship'], ['sign', 'only-one'], ['notarize', 'a', 'b']]) {
    const run = spawnSync('bash', [SCRIPT, ...args], { encoding: 'utf8' });
    assert.equal(run.status, 1, args.join(' '));
    assert.ok(run.stderr.includes('usage:'));
  }
});

test('the signature is what notarization asks for, and the ticket is stapled', () => {
  const text = read('tools/ci/macos_developer_id.sh');
  assert.ok(text.includes('--options runtime'), 'hardened runtime');
  assert.ok(text.includes('--timestamp'), 'secure timestamp');
  assert.ok(text.includes('"Developer ID Application: '), 'Developer ID identity, not a store one');
  assert.ok(text.includes('notarytool submit') && text.includes('--wait'));
  assert.ok(text.includes('notarytool log'), 'prints Apple\'s reasons when refused');
  assert.ok(text.indexOf('"$status" != "Accepted"') < text.indexOf('stapler staple'), 'staples only an accepted app');
  assert.ok(!/xoria/i.test(text), 'names no project, so other repos can use it');
  assert.ok(!/xoria/i.test(read('tools/ci/developer_id_entitlements.py')));
});

const SECRETS = ['APPLE_CERTIFICATE', 'APPLE_CERTIFICATE_PASSWORD', 'APPLE_TEAM_ID',
  'APPSTORE_API_KEY_ID', 'APPSTORE_API_ISSUER_ID', 'APPSTORE_API_KEY_P8'];

test('mac-notarize signs only with every secret, and always cleans up', () => {
  const body = read('.github/actions/mac-notarize/action.yml');
  for (const secret of SECRETS) assert.ok(body.includes(`inputs.${secret}`), secret);
  // The same certificate secrets eyeread.in already has: no second copy.
  assert.ok(!body.includes('DEVELOPER_ID_CERTIFICATE'));
  const steps = body.split('\n    - ').slice(1);
  const check = steps.find((s) => s.includes('id: secrets'));
  assert.ok(!check.includes('if:'), 'the check itself always runs');
  for (const step of steps) {
    if (step === check || step.includes('if: always()')) continue;
    assert.ok(step.includes("if: steps.secrets.outputs.ready == 'true'"), `gated: ${step.split('\n')[0]}`);
  }
  const cleanup = steps.find((s) => s.includes('if: always()'));
  assert.ok(cleanup.includes('delete-keychain') && cleanup.includes('AuthKey_'));
  assert.ok(body.includes('name: ${{ inputs.artifact }}-macos-signed'));
  assert.ok(body.indexOf('-macos-signed') < body.indexOf('echo "signed=true"'), 'marked signed only after the upload');
});

test('the Mac download gets its Bluetooth program before it is signed', () => {
  const body = read('.github/actions/mac-notarize/action.yml');
  const added = body.indexOf('build_bluetooth.sh mac "$APP/Contents/MacOS"');
  assert.ok(added > body.indexOf('name: Unpack the Mac app'));
  assert.ok(added < body.indexOf('macos_developer_id.sh sign'));
  // The script signs the other programs in the app too, or Apple refuses it.
  assert.ok(read('tools/ci/macos_developer_id.sh').includes('-path "$app/Contents/MacOS/*" -type f ! -name "$main"'));
  // What it builds from is on the signing machine.
  const checkout = read('.github/workflows/testflight.yml');
  for (const dir of ['native/bluetooth', 'addons/xoria_native/ios']) assert.ok(checkout.includes(`            ${dir}\n`), dir);
});

test('docs/signing.md names every secret the workflow reads', () => {
  const doc = read('docs/signing.md');
  for (const secret of SECRETS) {
    assert.ok(doc.includes(`\`${secret}\``) || doc.includes(secret), secret);
  }
});

for (const [caller, channel, environment] of [['nightly.yml', 'nightly', 'nightly'], ['release.yml', 'stable', 'release']]) {
  test(`${caller} notarizes the Mac zip and publishes the signed one only when it worked`, () => {
    const text = read(`.github/workflows/${caller}`);
    const notarize = job(text, 'testflight');
    assert.ok(notarize.includes('uses: ./.github/workflows/testflight.yml'));
    assert.ok(notarize.includes(`artifact: xoria-${channel}`));
    assert.ok(notarize.includes(`environment: ${environment}`));
    assert.ok(notarize.includes("needs.build.outputs.uploaded == 'true'"));
    // Only the stable release runs the tests itself.
    assert.equal(notarize.includes("needs.tests.result == 'success'"), caller === 'release.yml');
    const publish = job(text, 'publish');
    assert.ok(/needs: \[\w+, (tests, )?build, testflight\]/.test(publish));
    assert.ok(publish.includes('if: ${{ !cancelled()'), 'a failed notarization never stops publish');
    assert.ok(!publish.includes("needs.testflight.result == 'success'"));
    const swap = publish.split('\n      - ').filter((s) => s.includes('macos-signed') || s.includes('signed/xoria-'));
    assert.equal(swap.length, 2);
    for (const step of swap) assert.ok(step.includes("if: needs.testflight.outputs.signed == 'true'"));
    assert.ok(publish.indexOf(`name: xoria-${channel}\n`) < publish.indexOf('-macos-signed'), 'signed zip replaces the unsigned one');
    assert.ok(publish.includes("needs.testflight.outputs.signed == 'true' && 'macOS: signed and notarized"));
    assert.ok(publish.includes('right-click Xoria and choose Open'), 'the unsigned note stays for unsigned zips');
  });
}
