// About shows the version as the stores do, "0.1.0 (506885)": the build
// stamps the phone build number and the plain version into project.godot,
// and tools/ci/stamp_version.py writes them where the game reads them.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const root = new URL('../../', import.meta.url);
const stamper = new URL('tools/ci/stamp_version.py', root).pathname;
const workflow = readFileSync(new URL('.github/workflows/build-xoria.yml', root), 'utf8');

function project() {
  const dir = mkdtempSync(join(tmpdir(), 'xoria-stamp-'));
  const path = join(dir, 'project.godot');
  writeFileSync(path, 'config_version=5\n\n[application]\n\nconfig/name="Xoria"\n');
  return path;
}

test('the stamper writes the build number and the plain version for About', () => {
  const path = project();
  execFileSync('python3', [stamper, '0.1.0-dev.57.a3152f5', path]);
  execFileSync('python3', [stamper, '--build', '506885', '0.1.0', path]);
  execFileSync('python3', [stamper, '--build', '506886', '0.1.0', path]);
  const text = readFileSync(path, 'utf8');
  assert.match(text, /^config\/version="0\.1\.0-dev\.57\.a3152f5"$/m);
  assert.match(text, /^config\/build="506886"$/m, 'a second stamp replaces the first');
  assert.equal(text.match(/^config\/build=/gm).length, 1);
  assert.match(text, /^config\/short_version="0\.1\.0"$/m);
});

test('the stamper refuses a build number or version that is not plain', () => {
  const path = project();
  for (const args of [['--build', 'abc', '0.1.0'], ['--build', '506885', '0.1'], ['--build', '506885']]) {
    assert.throws(() => execFileSync('python3', [stamper, ...args, path], { stdio: 'pipe' }));
  }
});

test('the build stamps the phone build number into the game after the phone presets', () => {
  const phones = workflow.indexOf('- name: Stamp phone build numbers');
  const about = workflow.indexOf('- name: Stamp the build number for About');
  assert.ok(phones !== -1 && about > phones, 'reads back what the phone step stamped');
  assert.notEqual(workflow.indexOf('- name: Export', about), -1, 'before anything is exported');
  const step = workflow.slice(about, workflow.indexOf('\n      - name:', about + 1));
  assert.ok(step.includes("grep -m1 '^version/code='"));
  assert.ok(step.includes('stamp_version.py --build "$CODE" "$SHORT"'));
});

// Runs the build step's own version lines, as the workflow would.
function shownVersion(version) {
  const testVersion = workflow.match(/^  TEST_VERSION: "(.+)"$/m)[1];
  const start = workflow.indexOf('          SHORT=$(echo "$VERSION"');
  const end = workflow.indexOf('          sed -i', start);
  assert.ok(start !== -1 && end > start);
  const script = `${workflow.slice(start, end)}\necho "$SHORT"`;
  const env = { ...process.env, VERSION: version, TEST_VERSION: testVersion };
  return execFileSync('bash', ['-e', '-c', script], { env, encoding: 'utf8' }).trim();
}

test('phone builds show the test version until there is a stable tag', () => {
  assert.equal(shownVersion('0.0.0-nightly.202612230936'), '0.2.0');
  assert.equal(shownVersion('0.0.0-dev.57.a3152f5'), '0.2.0');
  assert.equal(shownVersion('1.0.0'), '1.0.0', 'a stable tag wins');
  assert.equal(shownVersion('1.0.0-nightly.202612230936'), '1.0.0');
});
