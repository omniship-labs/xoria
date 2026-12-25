// When a nightly tries its Mac jobs again (tools/ci/retry_nightly.mjs).
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { decide, MAX_ATTEMPTS, waitMinutes } from '../../tools/ci/retry_nightly.mjs';

const read = (name) => readFileSync(new URL(`../../.github/workflows/${name}`, import.meta.url), 'utf8');

const run = (over = {}) => ({ conclusion: 'failure', run_attempt: 1, run_number: 7, ...over });
const passed = { name: 'Build', conclusion: 'success', runner_id: 4, steps: [{}] };
const noMachine = { name: 'TestFlight / Mac', conclusion: 'cancelled', runner_id: 0, steps: [] };
const broken = { name: 'TestFlight / iPhone and iPad', conclusion: 'failure', runner_id: 9, steps: [{}] };
const stopped = { name: 'TestFlight / Mac', conclusion: 'cancelled', runner_id: 9, steps: [{}] };

test('a job that never got a machine is tried again', () => {
  const { retry, reason } = decide(run(), [passed, noMachine], [run()]);
  assert.equal(retry, true);
  assert.ok(reason.includes('TestFlight / Mac'));
});

test('a real failure or a job stopped midway is not', () => {
  assert.equal(decide(run(), [passed, broken], []).retry, false);
  assert.equal(decide(run(), [passed, stopped], []).retry, false);
});

test('a run that passed or was cancelled as a whole is not', () => {
  assert.equal(decide(run({ conclusion: 'success' }), [passed], []).retry, false);
  assert.equal(decide(run({ conclusion: 'cancelled' }), [noMachine], []).retry, false);
});

test('it stops after the last attempt', () => {
  assert.equal(decide(run({ run_attempt: MAX_ATTEMPTS - 1 }), [noMachine], []).retry, true);
  assert.equal(decide(run({ run_attempt: MAX_ATTEMPTS }), [noMachine], []).retry, false);
});

test('it never stops a newer nightly', () => {
  assert.equal(decide(run(), [noMachine], [run({ run_number: 8 }), run()]).retry, false);
  assert.equal(decide(run(), [noMachine], [run(), run({ run_number: 6 })]).retry, true);
});

test('the retry workflow follows the nightly by its name', () => {
  const name = read('nightly.yml').match(/^name: (.+)$/m)[1];
  assert.ok(read('nightly-retry.yml').includes(`workflows: [${name}]`));
});

test('a retry leaves a published nightly release alone', () => {
  const nightly = read('nightly.yml');
  for (const step of ['Create the nightly prerelease as a draft', 'Publish the draft']) {
    assert.ok(nightly.includes(`- name: ${step}\n        if: steps.existing.outputs.published != 'true'`), step);
  }
});

test('the website points at a published nightly even when TestFlight failed', () => {
  const pages = read('nightly.yml').split('\n  pages:\n')[1];
  assert.ok(pages.includes("if: ${{ !cancelled() && needs.publish.result == 'success' }}"));
});

test('each wait is twice the last, and fits in the job', () => {
  const waits = Array.from({ length: MAX_ATTEMPTS - 1 }, (_, i) => waitMinutes(i + 1));
  assert.deepEqual(waits, [5, 10, 20, 40, 80, 160]);
  assert.equal(decide(run({ run_attempt: 3 }), [noMachine], []).wait, 20);
  const limit = Number(read('nightly-retry.yml').match(/timeout-minutes: (\d+)/)[1]);
  assert.ok(limit > Math.max(...waits));
});

test('a run tried again by hand during the wait is left alone', () => {
  assert.equal(decide(run({ run_attempt: 3 }), [noMachine], [], 2).retry, false);
  assert.equal(decide(run({ run_attempt: 3, conclusion: null }), [noMachine], [], 2).retry, false);
});
