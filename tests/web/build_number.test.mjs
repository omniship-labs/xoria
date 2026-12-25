// The website and the phone builds of one commit show the same version.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { buildNumber, minutes, takenAt } from '../../tools/ci/build_number.mjs';

const read = (name) => readFileSync(new URL(`../../.github/workflows/${name}`, import.meta.url), 'utf8');
const build = read('build-xoria.yml');
const now = '2026-12-25T10:00:00Z';

test("a nightly's number is the minute its commit was made", () => {
  assert.equal(minutes('2026-12-25T01:21:10Z'), 515601);
  assert.equal(buildNumber('2026-12-25T02:16:14Z', '2026-12-25T01:21:23Z', now), minutes('2026-12-25T02:16:14Z'));
  assert.equal(buildNumber('2026-12-25T02:16:14Z', null, now), minutes('2026-12-25T02:16:14Z'));
});

test('a number the stores would refuse is replaced by the current minute', () => {
  for (const committed of ['2026-12-25T01:20:36Z', '2026-12-25T01:21:59Z']) {
    assert.equal(buildNumber(committed, '2026-12-25T01:21:23Z', now), minutes(now), committed);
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
  assert.ok(read('nightly.yml').includes('build-number: ${{ needs.stamp.outputs.build }}'));
});

test('the build step counts to the commit, or takes the number it is given', () => {
  const start = build.indexOf('          WHEN=$(git');
  const script = `${build.slice(start, build.indexOf('          if [ -n "$GIVEN"', start))}\necho "$CODE"`;
  const cwd = new URL('../../', import.meta.url).pathname;
  const run = (env) => execFileSync('bash', ['-e', '-c', script], { cwd, encoding: 'utf8', env: { ...process.env, PROJECT_DIR: '.', NUMBER: '', CHANNEL: 'test', ...env } }).trim();
  const commit = execFileSync('git', ['log', '-1', '--format=%cI'], { cwd, encoding: 'utf8' }).trim();
  assert.equal(run({}), String(minutes(commit)));
  assert.equal(run({ NUMBER: '515601' }), '515601');
  assert.ok(Number(run({ CHANNEL: 'stable' })) >= minutes(commit));
});
