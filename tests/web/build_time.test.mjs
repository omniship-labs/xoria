// The website and the phone builds of one commit show the same version.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { buildTime, takenAt } from '../../tools/ci/build_time.mjs';

const read = (name) => readFileSync(new URL(`../../.github/workflows/${name}`, import.meta.url), 'utf8');
const build = read('build-xoria.yml');
const now = '2026-12-25T10:00:00Z';
const seconds = (time) => new Date(time) / 1000;

test("a nightly's time is the one its commit was made at", () => {
  const committed = '2026-12-25T02:16:14Z';
  assert.equal(buildTime(committed, '2026-12-25T01:21:23Z', now), seconds(committed));
  assert.equal(buildTime(committed, null, now), seconds(committed));
});

test('a number the stores would refuse is replaced by the current time', () => {
  for (const committed of ['2026-12-25T01:20:36Z', '2026-12-25T01:21:59Z']) {
    assert.equal(buildTime(committed, '2026-12-25T01:21:23Z', now), seconds(now), committed);
  }
});

test('a nightly stopped before it took a number does not count', () => {
  const name = 'Pick the nightly version';
  assert.equal(takenAt([{ name, conclusion: 'cancelled', completed_at: now }], name), null);
  assert.equal(takenAt([{ name, conclusion: 'success', completed_at: now }], name), now);
  assert.equal(takenAt([], name), null);
  assert.ok(read('nightly.yml').includes(`name: ${name}\n`), 'the job it looks for');
});

test('every build stamps a number, the website too', () => {
  for (const step of ['Resolve version', 'Stamp phone build numbers', 'Stamp the build number for About']) {
    const start = build.indexOf(`- name: ${step}\n`);
    assert.ok(start !== -1, step);
    assert.ok(!build.slice(start, build.indexOf('run: |', start)).includes('if:'), `${step} always runs`);
  }
  assert.ok(read('nightly.yml').includes('build-time: ${{ needs.stamp.outputs.time }}'));
});

test('the number is a Pacific date and time, the same in the nightly and the build', () => {
  const format = 'TZ=America/Los_Angeles date -d "@$W" +%Y%m%d.%H%M';
  assert.ok(build.includes(format.replace('$W', '$WHEN')));
  assert.ok(read('nightly.yml').includes(format.replace('$W', '$TIME')));
  const start = build.indexOf('          WHEN="${TIME');
  const script = `${build.slice(start, build.indexOf('          if [ -n "$GIVEN"', start))}\necho "$CODE $WHEN"`;
  const cwd = new URL('../../', import.meta.url).pathname;
  const run = (env) => execFileSync('bash', ['-e', '-c', script], { cwd, encoding: 'utf8', env: { ...process.env, PROJECT_DIR: '.', TIME: '', CHANNEL: 'test', ...env } }).trim().split(' ');
  assert.equal(run({ TIME: String(seconds('2026-12-25T02:39:10Z')) })[0], '20261224.1839');
  const commit = execFileSync('git', ['log', '-1', '--format=%ct'], { cwd, encoding: 'utf8' }).trim();
  assert.equal(run({})[1], commit);
  assert.ok(Number(run({ CHANNEL: 'stable' })[1]) >= Number(commit));
});

test("Android's number keeps to 32 bits, the App Store's is the date", () => {
  assert.ok(build.includes('version\\/code=$ANDROID_CODE/'));
  assert.ok(build.includes('application\\/version=\\"$CODE\\"/'));
});
