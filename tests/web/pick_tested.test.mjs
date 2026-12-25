// Which commit a nightly builds (tools/ci/pick_tested.mjs).
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { lastBuilt, pick, stateOf } from '../../tools/ci/pick_tested.mjs';

const read = (name) => readFileSync(new URL(`../../.github/workflows/${name}`, import.meta.url), 'utf8');
const from = (states) => [Object.keys(states), (sha) => states[sha]];

test('the newest commit is built when its tests passed', () => {
  assert.deepEqual(pick(...from({ c: 'passed', b: 'passed' })), { sha: 'c', left: [] });
});

test('a commit whose tests failed or never ran is left out', () => {
  const { sha, left } = pick(...from({ d: 'failed', c: 'none', b: 'passed', a: 'passed' }));
  assert.equal(sha, 'b');
  assert.deepEqual(left, [{ sha: 'd', state: 'failed' }, { sha: 'c', state: 'none' }]);
});

test('tests still running are waited for, until time is up', () => {
  const states = from({ c: 'failed', b: 'running', a: 'passed' });
  assert.equal(pick(...states).wait, 'b');
  assert.equal(pick(...states, { timeUp: true }).sha, 'a');
});

test("a fresh push's run gets a moment to show up", () => {
  const states = from({ b: 'none', a: 'passed' });
  assert.equal(pick(...states, { polls: 0 }).wait, 'b');
  assert.equal(pick(...states, { polls: 2 }).sha, 'a');
});

test('a run by hand can build the newest commit whatever its tests say', () => {
  const script = new URL('../../tools/ci/pick_tested.mjs', import.meta.url).pathname;
  // No gh and no token here: it must not look anything up.
  const out = execFileSync(process.execPath, [script], { encoding: 'utf8', env: { UNTESTED: 'true', GITHUB_SHA: 'abcdef1234' } });
  assert.ok(out.includes('without checking its tests'));
  assert.ok(out.includes('sha=abcdef1234\nshould_run=true'));
  const nightly = read('nightly.yml');
  assert.match(nightly, /untested:\n.*\n\s+type: boolean\n\s+default: false/);
  assert.ok(nightly.includes('Built without checking its tests.'), 'the release says so');
});

test('nothing is built when no commit passed', () => {
  assert.equal(pick(...from({ b: 'failed', a: 'failed' })).sha, null);
});

test('only the job "test" decides', () => {
  const done = { status: 'completed', conclusion: 'failure' };
  assert.equal(stateOf(done, [{ name: 'test', conclusion: 'success' }, { name: 'pages / deploy', conclusion: 'failure' }]), 'passed');
  assert.equal(stateOf(done, [{ name: 'test', conclusion: 'failure' }]), 'failed');
  assert.equal(stateOf({ status: 'completed', conclusion: 'cancelled' }, []), 'none');
  assert.equal(stateOf({ status: 'in_progress' }, [{ name: 'tests / checks', conclusion: 'success' }]), 'running');
  assert.equal(stateOf({ status: 'in_progress' }, [{ name: 'test', conclusion: 'success' }]), 'passed', 'no wait for the exports');
  assert.equal(stateOf(undefined, []), 'none');
});

test('the last built commit comes from the last good nightly that made a tag', () => {
  const tags = [
    { name: 'nightly-v0.0.0-20261224-095234', sha: 'old' },
    { name: 'nightly-v0.0.0-20261225-012120', sha: 'good' },
    { name: 'nightly-v0.0.0-20261225-100000', sha: 'its upload failed' },
  ];
  const skipped = { created_at: '2026-12-26T09:50:00Z', updated_at: '2026-12-26T09:51:00Z' };
  const good = { created_at: '2026-12-25T01:20:55Z', updated_at: '2026-12-25T01:59:09Z' };
  assert.equal(lastBuilt([skipped, good], tags), 'good');
  assert.equal(lastBuilt([], tags), null);
});

test('the nightly builds, tags and describes the picked commit', () => {
  const nightly = read('nightly.yml');
  assert.ok(nightly.includes('node tools/ci/pick_tested.mjs'));
  assert.ok(nightly.includes('ref: ${{ needs.stamp.outputs.sha }}'));
  assert.ok(nightly.includes('target_commitish: ${{ needs.stamp.outputs.sha }}'));
  assert.ok(!nightly.includes('github.sha'), 'never the newest commit unseen');
  assert.ok(read('build-xoria.yml').includes('ref: ${{ inputs.ref }}'));
});
