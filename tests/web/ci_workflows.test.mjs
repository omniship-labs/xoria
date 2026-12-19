// Guards for the release pipeline: nightly and stable builds test the way
// pull requests do (sharded GUT, alongside the exports) and never publish
// before every test passed.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (name) => readFileSync(new URL(`../../.github/workflows/${name}`, import.meta.url), 'utf8');

// The text of one top-level job (two-space indent) in a workflow file.
function job(text, name) {
  const start = text.indexOf(`\n  ${name}:\n`);
  assert.notEqual(start, -1, `job ${name} not found`);
  const rest = text.slice(start + 1);
  const next = rest.slice(1).search(/\n {2}[a-z][\w-]*:\n/);
  return next === -1 ? rest : rest.slice(0, next + 1);
}

const shardCommand = 'python3 tools/ci/shard_tests.py ${{ matrix.shard }} 4';

test('the reusable build shards the GUT suite like the pull request checks', () => {
  const build = read('build.yml');
  const reusable = read('build-xoria.yml');
  assert.ok(job(build, 'gut').includes(shardCommand));
  const gut = job(reusable, 'gut');
  assert.ok(gut.includes(shardCommand));
  assert.ok(gut.includes('shard: [0, 1, 2, 3]'));
  assert.ok(!gut.includes('XORIA_SKIP_LADDER'), 'nightly and stable always run the AI ladder');
  assert.ok(!reusable.includes('-gconfig=res://.gutconfig.json'), 'no unsharded full-suite run');
});

test('the reusable build runs the non-Godot checks from the required check', () => {
  const required = job(read('build.yml'), 'test');
  const checks = job(read('build-xoria.yml'), 'checks');
  for (const step of ['export_theme.mjs --check', 'node --test tests/web/*.test.mjs', 'npm test']) {
    assert.ok(required.includes(step), `build.yml test has ${step}`);
    assert.ok(checks.includes(step), `build-xoria.yml checks has ${step}`);
  }
});

test('exports run alongside the tests, and tested reports the result', () => {
  const reusable = read('build-xoria.yml');
  assert.ok(!/\n {4}needs:/.test(job(reusable, 'export')), 'export waits for nothing');
  const gate = job(reusable, 'test');
  assert.ok(gate.includes('needs: [gut, checks]'));
  assert.ok(gate.includes('echo "passed=true"'));
  assert.ok(reusable.includes('value: ${{ jobs.test.outputs.passed }}'));
});

for (const caller of ['nightly.yml', 'release.yml']) {
  test(`${caller} publishes only after every test passed`, () => {
    const text = read(caller);
    for (const name of ['publish', 'testflight']) {
      const body = job(text, name);
      assert.ok(body.includes("needs.build.outputs.uploaded == 'true'"), `${name} waits for the files`);
      assert.ok(body.includes("needs.build.outputs.tested == 'true'"), `${name} waits for the tests`);
    }
  });
}
