// The Mac build for TestFlight: the "macOS App Store" export preset makes a
// sandboxed app, tools/ci/check_mac_app.py checks it before testflight.yml
// signs it, and the workflows keep it off the Releases page and upload it
// only with the Mac signing secrets.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const root = new URL('../../', import.meta.url).pathname;
const CHECK = join(root, 'tools/ci/check_mac_app.py');
const read = (path) => readFileSync(join(root, path), 'utf8');

// The text of one top-level job (two-space indent) in a workflow file.
function job(text, name) {
  const start = text.indexOf(`\n  ${name}:\n`);
  assert.notEqual(start, -1, `job ${name} not found`);
  const rest = text.slice(start + 1);
  const next = rest.slice(1).search(/\n {2}[a-z][\w-]*:\n/);
  return next === -1 ? rest : rest.slice(0, next + 1);
}

// The options of the export preset with this name, as key -> raw value.
function preset(name) {
  const text = read('export_presets.cfg');
  const head = text.indexOf(`\nname="${name}"\n`);
  assert.notEqual(head, -1, `preset ${name} not found`);
  const section = text.lastIndexOf('[preset.', head);
  const index = text.slice(section).match(/^\[preset\.(\d+)\]/)[1];
  const optStart = text.indexOf(`[preset.${index}.options]`);
  const optEnd = text.indexOf('\n[preset.', optStart + 1);
  const opts = {};
  for (const line of text.slice(optStart, optEnd === -1 ? undefined : optEnd).split('\n').slice(1)) {
    const eq = line.indexOf('=');
    if (eq > 0) opts[line.slice(0, eq)] = line.slice(eq + 1);
  }
  return { index: Number(index), opts, text };
}

const ARM64 = 0x0100000c;
const X86_64 = 0x01000007;

function entitlementsXml(keys) {
  const body = keys.map((k) => `<key>${k}</key>\n<true/>`).join('\n');
  return '<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" ' +
    '"http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n<plist version="1.0">\n<dict>\n' + body + '\n</dict>\n</plist>\n';
}

// A program with a fat header for the given CPUs and, somewhere after it, an
// entitlements blob as a code signature carries it.
function program(cpus, entitlementKeys) {
  const head = Buffer.alloc(8 + 20 * cpus.length);
  head.writeUInt32BE(0xcafebabe, 0);
  head.writeUInt32BE(cpus.length, 4);
  cpus.forEach((cpu, i) => head.writeInt32BE(cpu, 8 + 20 * i));
  const parts = [head, Buffer.from('<?xml version="1.0"?><plist><dict><key>other</key></dict></plist>junk')];
  if (entitlementKeys) {
    const xml = Buffer.from(entitlementsXml(entitlementKeys));
    const blobHead = Buffer.alloc(8);
    blobHead.writeUInt32BE(0xfade7171, 0);
    blobHead.writeUInt32BE(8 + xml.length, 4);
    parts.push(blobHead, xml);
  }
  return Buffer.concat(parts);
}

function icns(types) {
  const entries = types.map((t) => {
    const e = Buffer.alloc(16);
    e.write(t, 0, 'latin1');
    e.writeUInt32BE(16, 4);
    return e;
  });
  const head = Buffer.alloc(8);
  head.write('icns', 0, 'latin1');
  head.writeUInt32BE(8 + 16 * entries.length, 4);
  return Buffer.concat([head, ...entries]);
}

const GOOD_ENTITLEMENTS = [
  'com.apple.security.app-sandbox',
  'com.apple.security.network.client',
  'com.apple.security.network.server',
  'com.apple.security.files.pictures.read-write',
];

function bundle({
  version = '503000',
  bundleId = 'dev.omniship.xoria',
  localNetwork = true,
  cpus = [ARM64, X86_64],
  entitlements = GOOD_ENTITLEMENTS,
  icon = ['ic10', 'ic09'],
} = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'mac-'));
  const contents = join(dir, 'Xoria- Ultimate Tic Tac Toe.app', 'Contents');
  mkdirSync(join(contents, 'MacOS'), { recursive: true });
  mkdirSync(join(contents, 'Resources'), { recursive: true });
  const net = localNetwork ? '<key>NSLocalNetworkUsageDescription</key><string>Xoria looks for friends.</string>' : '';
  writeFileSync(join(contents, 'Info.plist'), `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Xoria- Ultimate Tic Tac Toe</string>
<key>CFBundleIdentifier</key><string>${bundleId}</string>
<key>CFBundleVersion</key><string>${version}</string>
<key>CFBundleIconFile</key><string>icon.icns</string>
<key>LSApplicationCategoryType</key><string>public.app-category.board-games</string>
${net}
</dict></plist>`);
  writeFileSync(join(contents, 'MacOS', 'Xoria- Ultimate Tic Tac Toe'), program(cpus, entitlements));
  writeFileSync(join(contents, 'Resources', 'icon.icns'), icns(icon));
  return dir;
}

function check(dir, ...extra) {
  try {
    return { code: 0, out: execFileSync('python3', ['-I', CHECK, dir, ...extra], { encoding: 'utf8' }) };
  } catch (err) {
    return { code: err.status, out: `${err.stdout}${err.stderr}` };
  }
}

test('a sandboxed universal app passes and its entitlements are kept for signing', () => {
  const dir = bundle();
  const out = join(dir, 'entitlements.plist');
  const result = check(dir, '--entitlements', out);
  assert.equal(result.code, 0, result.out);
  const written = readFileSync(out, 'utf8');
  for (const key of GOOD_ENTITLEMENTS) assert.ok(written.includes(`<key>${key}</key>`), key);
});

for (const [what, options, message] of [
  ['an unstamped build number', { version: '1.0.0' }, 'not a whole number'],
  ['another bundle ID', { bundleId: 'com.example.game' }, 'Bundle ID'],
  ['no local network line', { localNetwork: false }, 'NSLocalNetworkUsageDescription'],
  ['an Apple silicon only program', { cpus: [ARM64] }, 'universal binary'],
  ['no 1024 px icon', { icon: ['ic09', 'ic08'] }, '1024 px'],
  ['no sandbox', { entitlements: GOOD_ENTITLEMENTS.filter((k) => !k.endsWith('app-sandbox')) }, 'app-sandbox'],
  ['no network server', { entitlements: GOOD_ENTITLEMENTS.filter((k) => !k.endsWith('network.server')) }, 'network.server'],
  ['debugging left on', { entitlements: [...GOOD_ENTITLEMENTS, 'com.apple.security.get-task-allow'] }, 'get-task-allow'],
  ['no signature', { entitlements: null }, 'no entitlements'],
]) {
  test(`the check refuses ${what}`, () => {
    const result = check(bundle(options));
    assert.equal(result.code, 1, result.out);
    assert.ok(result.out.includes(message), result.out);
  });
}

test('the macOS App Store preset is sandboxed with only what the game uses', () => {
  const { opts } = preset('macOS App Store');
  assert.equal(opts['application/bundle_identifier'], '"dev.omniship.xoria"');
  assert.equal(opts['binary_format/architecture'], '"universal"');
  assert.equal(opts['codesign/codesign'], '1', 'ad-hoc signed on Linux, so the entitlements are in the app');
  assert.equal(opts['codesign/entitlements/app_sandbox/enabled'], 'true');
  assert.equal(opts['codesign/entitlements/app_sandbox/network_client'], 'true', 'online play');
  assert.equal(opts['codesign/entitlements/app_sandbox/network_server'], 'true', 'nearby play and the web build');
  assert.equal(opts['codesign/entitlements/app_sandbox/files_pictures'], '2', 'photo mode saves to Pictures');
  assert.equal(opts['codesign/entitlements/app_sandbox/device_bluetooth'], 'false', 'no Bluetooth code on the Mac');
  assert.equal(opts['notarization/notarization'], '0', 'the App Store needs no notarization');
  assert.ok(opts['application/additional_plist_content'].includes('NSLocalNetworkUsageDescription'));
  // build-xoria.yml stamps these lines, as for the phones.
  assert.ok('application/version' in opts && 'application/short_version' in opts);
});

test('export presets are numbered without gaps (Godot stops at the first missing one)', () => {
  const { text } = preset('macOS App Store');
  const numbers = [...text.matchAll(/^\[preset\.(\d+)\]$/gm)].map((m) => Number(m[1]));
  assert.deepEqual(numbers, numbers.map((_, i) => i));
});

test('the Mac App Store app goes in its own artifact, never on the Releases page', () => {
  const exp = job(read('.github/workflows/build-xoria.yml'), 'export');
  assert.ok(exp.includes('export_one "macOS App Store" build/macos-appstore/Xoria.zip'));
  assert.ok(exp.includes('name: xoria-${{ inputs.channel }}-macos-appstore'));
  assert.ok(!/cp build\/macos-appstore\/Xoria\.zip "dist\//.test(exp), 'never in dist/');
  // Uploaded before `uploaded` is set, so testflight.yml always finds it.
  assert.ok(exp.indexOf('xoria-${{ inputs.channel }}-macos-appstore') < exp.indexOf('Mark the artifact uploaded'));
});

for (const [caller, channel] of [['nightly.yml', 'nightly'], ['release.yml', 'stable']]) {
  test(`${caller} builds the Mac App Store app and hands it to testflight`, () => {
    const text = read(`.github/workflows/${caller}`);
    assert.ok(job(text, 'build').includes('mac-app-store: true'));
    assert.ok(job(text, 'testflight').includes(`mac-artifact: xoria-${channel}-macos-appstore`));
  });
}

test('the Mac upload runs only with every signing secret, and always cleans up', () => {
  const mac = job(read('.github/workflows/testflight.yml'), 'mac');
  for (const secret of ['APPLE_TEAM_ID', 'APPSTORE_API_KEY_ID', 'APPSTORE_API_ISSUER_ID', 'APPSTORE_API_KEY_P8',
    'APPLE_APP_STORE_CERTIFICATE', 'APPLE_APP_STORE_CERTIFICATE_PASSWORD']) {
    assert.ok(mac.includes(`secrets.${secret}`), secret);
  }
  assert.ok(!/secrets\.[A-Z_]*PROFILE/.test(mac), 'the profile comes from the API, not a secret');
  const steps = mac.split('\n      - ');
  const gated = steps.filter((s) => /security import|mac_app_store_profile\.py|macos_app_store\.sh sign|altool --upload-app|private_keys\/AuthKey/.test(s) && !s.includes('if: always()'));
  assert.equal(gated.length, 5);
  for (const step of gated) {
    assert.ok(step.includes("if: steps.secrets.outputs.ready == 'true'"), `gated: ${step.split('\n')[0]}`);
  }
  assert.ok(mac.includes('tools/ci/macos_app_store.sh check mac "$BUNDLE_ID"'), 'checks the app even without secrets');
  assert.ok(mac.includes('altool --validate-app'), 'validates before uploading');
  const cleanup = steps.find((s) => s.includes('if: always()'));
  assert.ok(cleanup.includes('delete-keychain') && cleanup.includes('AuthKey_'));
});

test('the Mac job names the app only in its env, so another app can reuse it', () => {
  const mac = job(read('.github/workflows/testflight.yml'), 'mac');
  const [head, ...rest] = mac.split('\n    steps:\n');
  assert.ok(head.includes('BUNDLE_ID: dev.omniship.xoria') && head.includes('APP_NAME: Xoria'));
  const steps = rest.join('');
  assert.ok(!steps.includes('dev.omniship.xoria'), 'no bundle ID in the steps');
  assert.ok(!/\bXoria\b/.test(steps), 'no app name in the steps');
  const script = read('tools/ci/macos_app_store.sh').split('\n').filter((l) => !l.startsWith('#')).join('\n');
  assert.ok(!script.includes('xoria') && !script.includes('Xoria'), 'the signing script names no app');
});

// tools/ci/mac_app_store_profile.py, with the App Store Connect API replaced
// by a fake that records each call.
const PROFILE_SCRIPT = join(root, 'tools/ci');

function profileRun(fake, identifier = 'dev.omniship.xoria', serial = '0A1B2C') {
  const code = `import sys, json, base64; sys.path.insert(0, ${JSON.stringify(PROFILE_SCRIPT)})
import mac_app_store_profile as m
fake = json.loads(${JSON.stringify(JSON.stringify(fake))})
calls = []
def call(method, path, body=None):
    calls.append([method, path, body])
    for key, value in fake.items():
        if f"{method} {path}".startswith(key):
            return value
    return {"data": []}
try:
    content, name, made = m.get_profile(call, ${JSON.stringify(identifier)}, ${JSON.stringify(serial)})
    print(json.dumps({"content": content.decode(), "name": name, "made": made, "calls": calls}))
except SystemExit as e:
    print(json.dumps({"error": str(e), "calls": calls}))`;
  return JSON.parse(execFileSync('python3', ['-I', '-c', code], { encoding: 'utf8' }));
}

const b64 = (s) => Buffer.from(s).toString('base64');
const BASE = {
  'GET /v1/bundleIds?': { data: [
    { id: 'B0', attributes: { identifier: 'dev.omniship.xoria.extra' } },
    { id: 'B1', attributes: { identifier: 'dev.omniship.xoria' } },
  ] },
  'GET /v1/certificates?': { data: [{ id: 'C1', attributes: { serialNumber: 'A1B2C' } }] },
};

test('an active Mac App Store profile with the signing certificate is reused', () => {
  const out = profileRun({ ...BASE,
    'GET /v1/bundleIds/B1/profiles': { data: [
      { id: 'P-ios', attributes: { profileType: 'IOS_APP_STORE', profileState: 'ACTIVE', name: 'iOS', profileContent: b64('ios') } },
      { id: 'P-old', attributes: { profileType: 'MAC_APP_STORE', profileState: 'ACTIVE', expirationDate: '2027-01-01', name: 'old', profileContent: b64('old') } },
      { id: 'P-new', attributes: { profileType: 'MAC_APP_STORE', profileState: 'ACTIVE', expirationDate: '2027-12-01', name: 'new', profileContent: b64('new') } },
      { id: 'P-bad', attributes: { profileType: 'MAC_APP_STORE', profileState: 'INVALID', expirationDate: '2028-01-01', name: 'bad', profileContent: b64('bad') } },
    ] },
    'GET /v1/profiles/P-old/certificates': { data: [{ id: 'C1' }] },
    'GET /v1/profiles/P-new/certificates': { data: [{ id: 'C1' }] },
  });
  assert.equal(out.error, undefined, out.error);
  assert.equal(out.content, 'new', 'the newest that fits');
  assert.equal(out.made, false);
  assert.ok(!out.calls.some(([method]) => method === 'POST'), 'makes nothing');
});

test('with no fitting profile one is made for the App ID and certificate', () => {
  const out = profileRun({ ...BASE,
    'GET /v1/bundleIds/B1/profiles': { data: [
      { id: 'P-other-cert', attributes: { profileType: 'MAC_APP_STORE', profileState: 'ACTIVE', name: 'x', profileContent: b64('x') } },
    ] },
    'GET /v1/profiles/P-other-cert/certificates': { data: [{ id: 'C9' }] },
    'POST /v1/profiles': { data: { id: 'P2', attributes: { name: 'dev.omniship.xoria Mac App Store (CI)', profileContent: b64('made') } } },
  });
  assert.equal(out.content, 'made');
  assert.equal(out.made, true);
  const [, , body] = out.calls.find(([method]) => method === 'POST');
  assert.equal(body.data.attributes.profileType, 'MAC_APP_STORE');
  assert.equal(body.data.relationships.bundleId.data.id, 'B1', 'the exact App ID, not a longer one');
  assert.deepEqual(body.data.relationships.certificates.data, [{ type: 'certificates', id: 'C1' }]);
});

test('a missing App ID or certificate stops with a clear message', () => {
  assert.match(profileRun({ ...BASE }, 'com.example.none').error, /No App ID com\.example\.none/);
  assert.match(profileRun({ ...BASE, 'GET /v1/certificates?': { data: [] } }).error, /No certificate with serial/);
});

test('an openssl ECDSA signature becomes the 64-byte JWT form', () => {
  const code = `import sys; sys.path.insert(0, ${JSON.stringify(PROFILE_SCRIPT)})
import mac_app_store_profile as m
r = bytes([0x80] + [1] * 31)  # high bit set: DER adds a leading zero
s = bytes([0, 0] + [2] * 30)  # leading zeros: DER drops them
def der_int(v):
    v = v.lstrip(b"\\x00")
    if v[0] & 0x80: v = b"\\x00" + v
    return bytes([2, len(v)]) + v
body = der_int(r) + der_int(s)
raw = m.der_to_raw(bytes([0x30, len(body)]) + body)
print(raw.hex())`;
  const hex = execFileSync('python3', ['-I', '-c', code], { encoding: 'utf8' }).trim();
  assert.equal(hex.length, 128);
  assert.equal(hex, '80' + '01'.repeat(31) + '0000' + '02'.repeat(30));
});
