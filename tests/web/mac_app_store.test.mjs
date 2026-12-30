// The Mac build for TestFlight: the "macOS App Store" export preset makes a
// sandboxed app, tools/ci/check_mac_app.py checks it before testflight.yml
// signs it, and the workflows keep it off the Releases page and upload it
// only with the Mac signing secrets.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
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
  'com.apple.security.device.bluetooth',
  'com.apple.security.files.pictures.read-write',
];

const GAME_CENTER_LIBRARY = 'libgamecenter.macos.template_release.universal.dylib';

function bundle({
  version = '600333',
  bundleId = 'dev.omniship.xoria',
  cpus = [ARM64, X86_64],
  entitlements = GOOD_ENTITLEMENTS,
  bluetooth = true,
  icon = ['ic10', 'ic09'],
  gameCenterCpus = [ARM64, X86_64],
} = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'mac-'));
  const contents = join(dir, 'Xoria- Ultimate Tic Tac Toe.app', 'Contents');
  mkdirSync(join(contents, 'MacOS'), { recursive: true });
  mkdirSync(join(contents, 'Resources'), { recursive: true });
  writeFileSync(join(contents, 'Info.plist'), `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Xoria- Ultimate Tic Tac Toe</string>
<key>CFBundleIdentifier</key><string>${bundleId}</string>
<key>CFBundleVersion</key><string>${version}</string>
<key>CFBundleIconFile</key><string>icon.icns</string>
<key>LSApplicationCategoryType</key><string>public.app-category.board-games</string>
${bluetooth ? '<key>NSBluetoothAlwaysUsageDescription</key><string>Xoria finds friends.</string>' : ''}
</dict></plist>`);
  writeFileSync(join(contents, 'MacOS', 'Xoria- Ultimate Tic Tac Toe'), program(cpus, entitlements));
  writeFileSync(join(contents, 'Resources', 'icon.icns'), icns(icon));
  if (gameCenterCpus) {
    mkdirSync(join(contents, 'Frameworks'));
    writeFileSync(join(contents, 'Frameworks', GAME_CENTER_LIBRARY), program(gameCenterCpus, null));
  }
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
  ['an unstamped build number', { version: '1.0.0' }, 'not a merge count'],
  ['another bundle ID', { bundleId: 'com.example.game' }, 'Bundle ID'],
  ['no Bluetooth line', { bluetooth: false }, 'NSBluetoothAlwaysUsageDescription'],
  ['no Bluetooth', { entitlements: GOOD_ENTITLEMENTS.filter((k) => !k.endsWith('device.bluetooth')) }, 'device.bluetooth'],
  ['an Apple silicon only program', { cpus: [ARM64] }, 'universal binary'],
  ['no 1024 px icon', { icon: ['ic09', 'ic08'] }, '1024 px'],
  ['no sandbox', { entitlements: GOOD_ENTITLEMENTS.filter((k) => !k.endsWith('app-sandbox')) }, 'app-sandbox'],
  ['no network client', { entitlements: GOOD_ENTITLEMENTS.filter((k) => !k.endsWith('network.client')) }, 'network.client'],
  ['incoming connections', { entitlements: [...GOOD_ENTITLEMENTS, 'com.apple.security.network.server'] }, 'network.server'],
  ['debugging left on', { entitlements: [...GOOD_ENTITLEMENTS, 'com.apple.security.get-task-allow'] }, 'get-task-allow'],
  ['no signature', { entitlements: null }, 'no entitlements'],
  ['an Apple silicon only Game Center library', { gameCenterCpus: [ARM64] }, 'Game Center library is not universal'],
]) {
  test(`the check refuses ${what}`, () => {
    const result = check(bundle(options));
    assert.equal(result.code, 1, result.out);
    assert.ok(result.out.includes(message), result.out);
  });
}

test('with --game-center the check requires the Game Center library; without, an app may leave it out', () => {
  const without = bundle({ gameCenterCpus: null });
  const strict = check(without, '--game-center');
  assert.equal(strict.code, 1, strict.out);
  assert.ok(strict.out.includes('No Game Center library'), strict.out);
  assert.equal(check(without).code, 0, 'another app without Game Center still passes');
  assert.equal(check(bundle(), '--game-center').code, 0);
});

test('the Mac job checks for Game Center, since this app carries the add-on', () => {
  const mac = read('.github/actions/testflight-mac/action.yml');
  assert.ok(read('.github/workflows/testflight.yml').includes('GAME_CENTER: "true"'));
  assert.ok(mac.includes('tools/ci/macos_app_store.sh check mac "$BUNDLE_ID" --game-center'));
});

test("library validation, only for Godot's ad-hoc signature, stays out of the store signature", () => {
  const dir = bundle({ entitlements: [...GOOD_ENTITLEMENTS, 'com.apple.security.cs.disable-library-validation'] });
  const out = join(dir, 'entitlements.plist');
  const result = check(dir, '--entitlements', out);
  assert.equal(result.code, 0, result.out);
  const written = readFileSync(out, 'utf8');
  assert.ok(!written.includes('disable-library-validation'), written);
  assert.ok(written.includes('com.apple.security.app-sandbox'));
});

test('the Mac App Store app is exported with the Game Center add-on, the other desktop builds without', () => {
  const exp = job(read('.github/workflows/build-xoria.yml'), 'export');
  const fetch = exp.indexOf('bash tools/ci/fetch_game_center.sh');
  const store = exp.indexOf('export_one "macOS App Store"');
  assert.notEqual(fetch, -1);
  assert.ok(fetch < store, 'the add-on is in the project before the Mac App Store export');
  for (const other of ['export_one macOS build/macos/', 'export_one Windows', 'export_one Linux', 'export_one Android']) {
    const at = exp.indexOf(other);
    assert.notEqual(at, -1, other);
    assert.ok(at < fetch, `${other} comes before the add-on goes in`);
  }
  assert.ok(store < exp.indexOf('--export-release iOS'), 'still before the iPhone export');
});

test('the Mac signature asks for Game Center when the app has the library, and only with a profile that allows it', () => {
  const sign = read('tools/ci/macos_app_store.sh');
  assert.ok(sign.includes('Add :com.apple.developer.game-center bool true'));
  assert.ok(sign.includes('compgen -G "$app/Contents/Frameworks/libgamecenter.macos.*.dylib"'), 'only for an app with the library');
  const profileCheck = sign.indexOf('Print :Entitlements:com.apple.developer.game-center');
  assert.notEqual(profileCheck, -1);
  assert.ok(profileCheck < sign.indexOf('embedded.provisionprofile"'), 'checked before the profile goes in');
  assert.ok(sign.indexOf('Add :com.apple.developer.game-center') < sign.indexOf('--entitlements "$ent" "$app"'));
});

function addOnZip(withMac) {
  const dir = mkdtempSync(join(tmpdir(), 'gck-'));
  const bin = join(dir, 'addons', 'gamecenter', 'bin');
  mkdirSync(join(bin, 'libgamecenter.ios.xcframework'), { recursive: true });
  writeFileSync(join(bin, 'libgamecenter.ios.xcframework', 'Info.plist'), 'x');
  writeFileSync(join(dir, 'addons', 'gamecenter', 'plugin.cfg'), '[plugin]\n');
  if (withMac) writeFileSync(join(bin, GAME_CENTER_LIBRARY), 'x');
  execFileSync('zip', ['-q', '-r', 'addon.zip', 'addons'], { cwd: dir });
  return join(dir, 'addon.zip');
}

function fetchAddOn(zip) {
  const project = mkdtempSync(join(tmpdir(), 'proj-'));
  writeFileSync(join(project, 'project.godot'), '[editor_plugins]\n\nenabled=PackedStringArray()\n');
  const sha = execFileSync('sha256sum', [zip], { encoding: 'utf8' }).split(' ')[0];
  try {
    const out = execFileSync('bash', [join(root, 'tools/ci/fetch_game_center.sh')], {
      cwd: project, encoding: 'utf8', stdio: 'pipe',
      env: { ...process.env, ARCHIVE: zip, EXPECTED_SHA256: sha },
    });
    return { code: 0, out, project };
  } catch (err) {
    return { code: err.status, out: `${err.stdout}${err.stderr}`, project };
  }
}

test('the add-on fetch insists on the Mac library as well as the iPhone one', () => {
  const good = fetchAddOn(addOnZip(true));
  assert.equal(good.code, 0, good.out);
  assert.ok(readFileSync(join(good.project, 'project.godot'), 'utf8').includes('res://addons/gamecenter/plugin.cfg'));
  const bad = fetchAddOn(addOnZip(false));
  assert.equal(bad.code, 1, bad.out);
  assert.ok(bad.out.includes('no Mac library'), bad.out);
});

test('the macOS App Store preset is sandboxed with only what the game uses', () => {
  const { opts, text } = preset('macOS App Store');
  const head = text.slice(text.indexOf('name="macOS App Store"')).split('.options]')[0];
  assert.match(head, /^custom_features="relay_only"$/m, 'game/main.gd opens no port in this build');
  assert.match(head, /^exclude_filter=".*xoria-web\.zip"$/m, 'no web build to serve');
  assert.equal(opts['application/bundle_identifier'], '"dev.omniship.xoria"');
  assert.equal(opts['binary_format/architecture'], '"universal"');
  assert.equal(opts['codesign/codesign'], '1', 'ad-hoc signed on Linux, so the entitlements are in the app');
  assert.equal(opts['codesign/entitlements/app_sandbox/enabled'], 'true');
  assert.equal(opts['codesign/entitlements/app_sandbox/network_client'], 'true', 'online play');
  // App Review turned down 1.0.0 over this one (28 Dec 2026): the store build
  // reaches friends through the relay, so nothing connects to it.
  assert.equal(opts['codesign/entitlements/app_sandbox/network_server'], 'false', 'no incoming connections');
  assert.equal(opts['codesign/entitlements/app_sandbox/files_pictures'], '2', 'photo mode saves to Pictures');
  assert.equal(opts['codesign/entitlements/app_sandbox/device_bluetooth'], 'true', 'friends close by');
  assert.equal(opts['notarization/notarization'], '0', 'the App Store needs no notarization');
  assert.ok(!opts['application/additional_plist_content'].includes('NSLocalNetworkUsageDescription'), 'nothing on the local network');
  assert.ok(opts['application/additional_plist_content'].includes('NSBluetoothAlwaysUsageDescription'));
  assert.ok(opts['application/additional_plist_content'].includes('<string>xoria</string>'), 'invite links open it');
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
  const mac = read('.github/actions/testflight-mac/action.yml');
  for (const secret of ['APPLE_TEAM_ID', 'APPSTORE_API_KEY_ID', 'APPSTORE_API_ISSUER_ID', 'APPSTORE_API_KEY_P8',
    'APPLE_APP_STORE_CERTIFICATE', 'APPLE_APP_STORE_CERTIFICATE_PASSWORD']) {
    assert.ok(mac.includes(`inputs.${secret}`), secret);
  }
  assert.ok(!/inputs\.[A-Z_]*PROFILE/.test(mac), 'the profile comes from the API, not a secret');
  assert.ok(mac.includes('app_store_profile.sh "$BUNDLE_ID" macos app'), 'fastlane fetches the profile');
  const steps = mac.split('\n    - ');
  const gated = steps.filter((s) => /signing_keychain\.sh setup|app_store_profile\.sh|macos_app_store\.sh sign|altool --upload-app|private_keys\/AuthKey/.test(s) && !s.includes('if: always()'));
  assert.equal(gated.length, 5);
  for (const step of gated) {
    assert.ok(step.includes("if: steps.secrets.outputs.ready == 'true'"), `gated: ${step.split('\n')[0]}`);
  }
  assert.ok(mac.includes('tools/ci/macos_app_store.sh check mac "$BUNDLE_ID"'), 'checks the app even without secrets');
  assert.ok(mac.includes('altool --validate-app'), 'validates before uploading');
  const cleanup = steps.find((s) => s.includes('if: always()'));
  assert.ok(cleanup.includes('signing_keychain.sh cleanup') && cleanup.includes('AuthKey_') && cleanup.includes('asc_api_key.json'));
});

// Seen in the 20 Dec nightly: fastlane refuses any other file name, even for
// a Mac profile ("The output name must end with .mobileprovision").
test('fastlane is asked for a profile file name it accepts', () => {
  const calls = ['iphone', 'mac'].flatMap((part) => read(`.github/actions/testflight-${part}/action.yml`)
    .match(/app_store_profile\.sh "\$\w+" \w+ \w+/g));
  assert.equal(calls.length, 5, 'one for the iPhone app, its widgets, its iMessage game, its App Clip, and the Mac');
  assert.equal(new Set(calls.map((c) => c.split(' ').at(-1))).size, 5, 'each in a file of its own');
  assert.ok(read('tools/ci/app_store_profile.sh').includes('filename:"$name.mobileprovision"'));
});

// Seen in the 20 Dec nightly: Xcode's automatic signing made a new
// development certificate on every run until Apple refused.
test('the iPhone upload signs with the team certificate when it is there', () => {
  const upload = read('.github/actions/testflight-iphone/action.yml');
  assert.ok(upload.includes('inputs.APPLE_APP_STORE_CERTIFICATE'));
  assert.ok(upload.includes('echo "manual=true"'));
  const steps = upload.split('\n    - ');
  for (const marker of ['signing_keychain.sh setup', 'app_store_profile.sh']) {
    const step = steps.find((s) => s.includes(marker));
    assert.ok(step, marker);
    assert.ok(step.includes("if: steps.secrets.outputs.manual == 'true'"), `only with the certificate: ${marker}`);
  }
  const archive = steps.find((s) => s.startsWith('name: Archive the iPhone app'));
  assert.ok(archive.includes('CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Apple Distribution"'));
  // Each target gets its own profile in the project, so the app and its
  // widgets don't share one profile on the command line.
  assert.ok(!archive.includes('PROVISIONING_PROFILE_SPECIFIER'));
  const profiles = steps.find((s) => s.includes('tools/ios/set_profiles.rb'));
  assert.ok(profiles, 'sets a profile per target');
  assert.ok(profiles.includes("if: steps.secrets.outputs.manual == 'true'"));
  assert.ok(profiles.includes('"$BUNDLE_ID=$PROFILE_NAME"') && profiles.includes('"$WIDGETS_ID=$WIDGETS_PROFILE_NAME"'));
  assert.ok(profiles.includes('"$MESSAGES_ID=$MESSAGES_PROFILE_NAME"'), 'the iMessage game has its own profile');
  assert.ok(profiles.includes('"$CLIP_ID=$CLIP_PROFILE_NAME"'), 'the App Clip has its own profile');
  const exportStep = steps.find((s) => s.includes('-exportArchive'));
  assert.ok(exportStep.includes('<key>signingStyle</key><string>manual</string>'));
  assert.ok(exportStep.includes('<key>${MESSAGES_ID}</key><string>${MESSAGES_PROFILE_NAME}</string>'));
  assert.ok(exportStep.includes('<key>${CLIP_ID}</key><string>${CLIP_PROFILE_NAME}</string>'));
  const cleanup = steps.find((s) => s.includes('if: always()'));
  assert.ok(cleanup.includes('signing_keychain.sh cleanup'));
});

test('the Mac part names the app only in the job\'s env, so another app can reuse it', () => {
  const mac = read('.github/actions/testflight-mac/action.yml');
  const env = read('.github/workflows/testflight.yml');
  assert.ok(env.includes('BUNDLE_ID: dev.omniship.xoria') && env.includes('APP_NAME: Xoria'));
  const steps = mac.split('\n  steps:\n')[1];
  assert.ok(!steps.includes('dev.omniship.xoria'), 'no bundle ID in the steps');
  assert.ok(!/\bXoria\b/.test(steps), 'no app name in the steps');
  const script = read('tools/ci/macos_app_store.sh').split('\n').filter((l) => !l.startsWith('#')).join('\n');
  assert.ok(!script.includes('xoria') && !script.includes('Xoria'), 'the signing script names no app');
});

test('everything that needs a Mac runs on one machine, and one failed part never stops the others', () => {
  const text = read('.github/workflows/testflight.yml');
  assert.equal((text.match(/runs-on: (macos|xcode)-/g) || []).length, 1);
  const body = job(text, 'apple');
  const steps = body.split('\n      - ');
  const parts = ['testflight-iphone', 'testflight-mac', 'mac-notarize'];
  for (const part of parts) {
    const step = steps.find((s) => s.includes(`uses: ./.github/actions/${part}`));
    assert.ok(step, part);
    assert.ok(step.includes('continue-on-error: true'), `${part} lets the next part run`);
    assert.ok(step.includes('steps.earlier.outputs.'), `${part} is skipped once it worked`);
  }
  const last = steps.at(-1);
  for (const id of ['iphone', 'mac', 'download']) assert.ok(last.includes(`steps.${id}.outcome`), id);
  assert.ok(last.includes('exit "$FAILED"'), 'a failed part still fails the job');
  for (const caller of ['nightly.yml', 'release.yml']) {
    assert.ok(!read(`.github/workflows/${caller}`).includes('runs-on: macos'), caller);
  }
});

// App Store Connect refuses a build number it already has.
test('a second attempt finds what the first one uploaded', () => {
  const text = read('.github/workflows/testflight.yml');
  for (const [part, name] of [['testflight-iphone', 'iphone-uploaded'], ['testflight-mac', 'mac-uploaded'], ['mac-notarize', '${{ inputs.artifact }}-macos-signed']]) {
    const action = read(`.github/actions/${part}/action.yml`);
    assert.ok(text.includes(`found ${name}`) || text.includes(`found "${name.replace('${{ inputs.artifact }}', '$ARTIFACT')}"`), name);
    assert.ok(action.includes(`name: ${name}\n`), name);
  }
});

test('every build and release job has a name of its own on the run page', () => {
  for (const file of ['nightly.yml', 'release.yml', 'build-xoria.yml', 'testflight.yml']) {
    const body = read(`.github/workflows/${file}`).split('\njobs:\n')[1];
    const jobs = [...body.matchAll(/^ {2}([a-z][\w-]*):\n(.*)$/gm)];
    assert.ok(jobs.length > 0, file);
    for (const [, id, firstLine] of jobs) {
      assert.match(firstLine, /^ {4}name: \S/, `${file}: job ${id} has no name`);
    }
  }
});

// Seen in the 20 Dec rerun: fastlane 2.243 refused a key file that pointed at
// the .p8 ("missing field(s): key"); it wants the key's text in "key".
test("fastlane's API key file carries the key's text", () => {
  const script = read('tools/ci/app_store_profile.sh');
  assert.ok(script.includes('--rawfile key "$KEY_PATH"'));
  assert.ok(script.includes('key: $key') && !script.includes('key_filepath'));
});

// Runs the script with stand-ins for the Mac tools.
test('the profile script hands back only the profile\'s name, and stops when fastlane fails', () => {
  const dir = mkdtempSync(join(tmpdir(), 'profile-'));
  const tool = (name, body) => writeFileSync(join(dir, name), `#!/bin/bash\n${body}\n`, { mode: 0o755 });
  tool('fastlane', 'echo "fastlane log"; echo "$@" > "$RUNNER_TEMP/args"; exit "${FASTLANE_EXIT:-0}"');
  tool('security', 'echo "<plist/>"');
  tool('PlistBuddy', 'echo "Xoria App Store"');
  writeFileSync(join(dir, 'key.p8'), 'KEY TEXT');
  const script = join(dir, 'script.sh');
  writeFileSync(script, read('tools/ci/app_store_profile.sh').replaceAll('/usr/libexec/PlistBuddy', 'PlistBuddy'));
  const run = (extra = {}) => spawnSync('bash', [script, 'some.app', 'ios', 'widgets'], {
    encoding: 'utf8',
    env: { PATH: `${dir}:${process.env.PATH}`, RUNNER_TEMP: dir, KEY_ID: 'K', ISSUER_ID: 'I', KEY_PATH: join(dir, 'key.p8'), ...extra },
  });
  const ok = run();
  assert.equal(ok.status, 0, ok.stderr);
  assert.equal(ok.stdout, 'Xoria App Store\n');
  assert.match(readFileSync(join(dir, 'args'), 'utf8'), /app_identifier:some\.app platform:ios .*filename:widgets\.mobileprovision/);
  assert.equal(JSON.parse(readFileSync(join(dir, 'asc_api_key.json'), 'utf8')).key, 'KEY TEXT');
  const failed = run({ FASTLANE_EXIT: '1' });
  assert.notEqual(failed.status, 0);
  assert.equal(failed.stdout, '');
});

test('folder access entitlements use the keys App Store Connect accepts', () => {
  // The preset asks for the Pictures folder (photo mode saves there), and
  // Godot writes that as com.apple.security.files.pictures.*, which the
  // upload refused on 20 Dec 2026 (error 90285).
  assert.match(read('export_presets.cfg'), /files_pictures=2/);
  const sign = read('tools/ci/macos_app_store.sh');
  assert.match(sign, /for folder in pictures music movies/);
  assert.match(sign, /Delete :\$wrong/);
  assert.match(sign, /Add :com\.apple\.security\.assets\.\$folder\.\$access bool true/);
  const swap = sign.indexOf('com.apple.security.assets.');
  const signApp = sign.indexOf('--entitlements "$ent" "$app"');
  assert.ok(swap > 0 && swap < signApp, 'the keys are swapped before the app is signed');
});

test('the Bluetooth program goes into the store app before it is signed, in the app\'s own sandbox', () => {
  const action = read('.github/actions/testflight-mac/action.yml');
  const added = action.indexOf('build_bluetooth.sh mac');
  assert.ok(added > action.indexOf('name: Unpack and check the Mac app'));
  assert.ok(added !== -1 && added < action.indexOf('macos_app_store.sh sign'));
  const script = read('tools/ci/macos_app_store.sh');
  assert.ok(script.indexOf('sandboxed_helper.entitlements') < script.indexOf('--entitlements "$ent" "$app"'), 'before the app itself');
  // Apple takes exactly these two on a program that runs in its app's sandbox.
  const keys = [...read('tools/ci/sandboxed_helper.entitlements').matchAll(/<key>(.*?)<\/key>/g)].map((m) => m[1]);
  assert.deepEqual(keys, ['com.apple.security.app-sandbox', 'com.apple.security.inherit']);
});
