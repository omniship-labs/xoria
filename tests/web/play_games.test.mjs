// Google Play Games: the pinned plugin and where the build puts it, the check
// on the finished bundle, and the sheet of achievements for Play Console.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';

const root = new URL('../../', import.meta.url).pathname;
const read = (name) => readFileSync(join(root, name), 'utf8');

function run(command, args, options = {}) {
  try {
    return { code: 0, out: execFileSync(command, args, { encoding: 'utf8', stdio: 'pipe', ...options }) };
  } catch (err) {
    return { code: err.status, out: `${err.stdout}${err.stderr}` };
  }
}

// A zip of the given files (name -> text).
function zip(files) {
  const dir = mkdtempSync(join(tmpdir(), 'zip-'));
  for (const [name, text] of Object.entries(files)) {
    mkdirSync(join(dir, dirname(name)), { recursive: true });
    writeFileSync(join(dir, name), text);
  }
  execFileSync('zip', ['-q', '-r', 'made.zip', '.'], { cwd: dir });
  return join(dir, 'made.zip');
}

const FROM = 'addons/GodotPlayGameServices';
const LIBRARY = 'GodotPlayGameServices-release.aar';

function fetchPlugin(archive, sha) {
  const project = mkdtempSync(join(tmpdir(), 'proj-'));
  const EXPECTED_SHA256 = sha ?? execFileSync('sha256sum', [archive], { encoding: 'utf8' }).split(' ')[0];
  const env = { ...process.env, ARCHIVE: archive, EXPECTED_SHA256 };
  return { project, ...run('bash', [join(root, 'tools/ci/fetch_play_games.sh')], { cwd: project, env }) };
}

test('the plugin fetch takes only the library and its licence, and only the pinned file', () => {
  const archive = zip({ [`${FROM}/bin/release/${LIBRARY}`]: 'x', [`${FROM}/LICENSE`]: 'MIT', [`${FROM}/export_plugin.gd`]: 'x' });
  const good = fetchPlugin(archive);
  assert.equal(good.code, 0, good.out);
  assert.ok(existsSync(join(good.project, 'addons/play_games', LIBRARY)));
  assert.ok(existsSync(join(good.project, 'addons/play_games/LICENSE')));
  assert.ok(!existsSync(join(good.project, FROM)), "the plugin's own scripts stay out");

  const swapped = fetchPlugin(archive, '0'.repeat(64));
  assert.equal(swapped.code, 1);
  assert.ok(swapped.out.includes('expected 0000'), swapped.out);

  const empty = fetchPlugin(zip({ [`${FROM}/LICENSE`]: 'MIT' }));
  assert.equal(empty.code, 1);
  assert.ok(empty.out.includes(`no ${LIBRARY}`), empty.out);
});

test('only the Play bundle is built with the plugin, and it is checked', () => {
  const build = read('.github/workflows/build-xoria.yml');
  const order = [
    'export_one Android build/android/Xoria.apk',
    'bash tools/ci/fetch_play_games.sh',
    '--export-release "Android Play"',
    'rm -rf addons/play_games',
    'bash tools/ci/check_play_games.sh build/android/Xoria.aab',
    '--export-release iOS',
  ].map((step) => {
    assert.equal(build.split(step).length, 2, `${step} is there once`);
    return build.indexOf(step);
  });
  assert.deepEqual(order, [...order].sort((a, b) => a - b), 'in this order');
  assert.ok(read('addons/xoria_native/play_games_export.gd').includes(`play_games/${LIBRARY}`));
  assert.ok(read('.gitignore').includes('/addons/play_games/'), 'the library is never committed');
});

test('every Android build is checked for our own native code', () => {
  const build = read('.github/workflows/build-xoria.yml');
  for (const app of ['build/android/Xoria.apk', 'build/android/Xoria.aab']) {
    assert.ok(build.includes(`bash tools/ci/check_android_native.sh ${app}`), app);
  }
  assert.ok(build.includes('export_one Android build/android/Xoria.apk --install-android-build-template'));
  const MANIFEST = 'org.godotengine.plugin.v2.XoriaNative xoria.omniship.dev android.permission.BLUETOOTH_SCAN';
  const files = {
    'classes.dex': 'Ldev/omniship/xoria/XoriaNative; Ldev/omniship/xoria/XoriaBle;',
    // An APK keeps its manifest's text as UTF-16.
    'AndroidManifest.xml': [...MANIFEST].join('\0'),
  };
  const check = (changes) => run('bash', [join(root, 'tools/ci/check_android_native.sh'), zip({ ...files, ...changes })]);
  const good = check({});
  assert.equal(good.code, 0, good.out);
  for (const [changes, says] of [
    [{ 'classes.dex': 'x' }, 'no native Android code'],
    [{ 'AndroidManifest.xml': 'xoria.omniship.dev' }, 'in its manifest'],
    [{ 'AndroidManifest.xml': 'org.godotengine.plugin.v2.XoriaNative' }, 'no invite links'],
    [{ 'classes.dex': 'Ldev/omniship/xoria/XoriaNative;' }, 'no Bluetooth code'],
    [{ 'AndroidManifest.xml': `${MANIFEST} android.permission.ACCESS_FINE_LOCATION` }, "player's location"],
  ]) {
    const bad = check(changes);
    assert.equal(bad.code, 1, says);
    assert.ok(bad.out.includes(says), bad.out);
  }
});

test('the bundle check wants the plugin, the game id and no advertising ID', () => {
  const id = read('net/play_games_ids.gd').match(/^const GAME_ID := "(\d+)"$/m)[1];
  const manifest = 'org.godotengine.plugin.v2.GodotPlayGameServices com.google.android.gms.games.APP_ID';
  const files = {
    'base/dex/classes.dex': 'Lcom/x/godotplaygameservices/GodotAndroidPlugin;',
    'base/manifest/AndroidManifest.xml': manifest,
    'base/resources.pb': id,
  };
  const check = (changes) => run('bash', [join(root, 'tools/ci/check_play_games.sh'), zip({ ...files, ...changes }), id]);
  const good = check({});
  assert.equal(good.code, 0, good.out);
  for (const [changes, says] of [
    [{ 'base/dex/classes.dex': 'x' }, 'no Google Play Games plugin'],
    [{ 'base/manifest/AndroidManifest.xml': 'org.godotengine.plugin.v2.GodotPlayGameServices' }, 'id in its manifest'],
    [{ 'base/resources.pb': 'x' }, `no game id ${id}`],
    [{ 'base/manifest/AndroidManifest.xml': `${manifest} com.google.android.gms.permission.AD_ID` }, 'advertising ID'],
  ]) {
    const bad = check(changes);
    assert.equal(bad.code, 1, says);
    assert.ok(bad.out.includes(says), bad.out);
  }
});

test("the sheet for Play Console holds every achievement and keeps to Google's rules", () => {
  const out = execFileSync('python3', [join(root, 'tools/play/make_achievements_zip.py'), '--csv'], { encoding: 'utf8' });
  const rows = out.trim().split('\n').map((line) => line.split(','));
  const list = read('core/achievements.gd').split('const LIST')[1].split('\n]')[0];
  assert.equal(rows.length, [...list.matchAll(/"id": "/g)].length);
  assert.ok(rows.every((r) => r.length === 7), 'no text with a comma in it');
  assert.equal(new Set(rows.map((r) => r[0])).size, rows.length, 'names are unique');
  let total = 0;
  for (const [name, text, counted, steps, state, points, order] of rows) {
    assert.ok(name && name.length <= 100 && text && text.length <= 500, name);
    assert.equal(counted, steps ? 'True' : 'False', name);
    if (steps) assert.ok(Number(steps) >= 2, name);
    assert.equal(state, name === 'Humble pie' ? 'Hidden' : 'Revealed', name);
    assert.ok(points % 5 === 0 && points >= 5 && points <= 200, `${name}: ${points} points`);
    assert.ok(Number(order) > 0);
    total += Number(points);
  }
  assert.ok(total <= 2000, `${total} points`);
});
