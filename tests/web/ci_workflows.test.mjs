// Guards for the CI pipeline: nightly and stable builds test the way pull
// requests do (sharded GUT, alongside the exports) and never publish before
// every test passed; the visual tests run one job per route.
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

const shardCommand = 'bash tools/ci/run_gut_parallel.sh ${{ matrix.job }} 2 4';
const shardList = 'job: [0, 1]';

test('the reusable build shards the GUT suite like the pull request checks', () => {
  const build = read('build.yml');
  const reusable = read('build-xoria.yml');
  for (const gut of [job(build, 'gut'), job(reusable, 'gut')]) {
    assert.ok(gut.includes(shardCommand));
    assert.ok(gut.includes(shardList));
  }
  const gut = job(reusable, 'gut');
  assert.ok(!gut.includes('XORIA_SKIP_LADDER'), 'nightly and stable always run the AI ladder');
  assert.ok(!reusable.includes('-gconfig=res://.gutconfig.json'), 'no unsharded full-suite run');
});

test('pull requests and the reusable build run the same non-Godot checks', () => {
  const prChecks = job(read('build.yml'), 'checks');
  const checks = job(read('build-xoria.yml'), 'checks');
  for (const step of ['export_theme.mjs --check', 'node --test tests/web/*.test.mjs', 'npm test']) {
    assert.ok(prChecks.includes(step), `build.yml checks has ${step}`);
    assert.ok(checks.includes(step), `build-xoria.yml checks has ${step}`);
  }
});

test('the required test check only gathers results, after the shards and checks', () => {
  const required = job(read('build.yml'), 'test');
  assert.ok(required.includes('needs: [gut, checks]'));
  assert.ok(!required.includes('actions/checkout'), 'runs no tests itself');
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
    // testflight.yml compiles the Xcode project, so no second macOS job.
    assert.ok(job(text, 'build').includes('ios-check: false'));
    for (const name of ['publish', 'testflight']) {
      const body = job(text, name);
      assert.ok(body.includes("needs.build.outputs.uploaded == 'true'"), `${name} waits for the files`);
      assert.ok(body.includes("needs.build.outputs.tested == 'true'"), `${name} waits for the tests`);
    }
  });
}

test('testflight compiles the Xcode project even without App Store Connect secrets', () => {
  const upload = job(read('testflight.yml'), 'upload');
  assert.ok(upload.includes("if: steps.secrets.outputs.ready != 'true'"));
  assert.ok(upload.includes('CODE_SIGNING_ALLOWED=NO build'));
});

test('the visual tests run two routes at a time in each capture job', async () => {
  const { ROUTES, SHOTS } = await import('../visual/shots.mjs');
  const capture = job(read('visual.yml'), 'capture');
  const pairs = Array.from({ length: Math.ceil(ROUTES.length / 2) }, (_, i) => i).join(', ');
  assert.ok(capture.includes(`pair: [${pairs}]`), `visual.yml lists pairs ${pairs} for ${ROUTES.length} routes`);
  assert.ok(capture.includes('XORIA_ROUTE=$route XORIA_PORT=$((4380 + route))'));
  assert.ok(capture.includes('visual-screenshots-${{ matrix.variant }}-${{ matrix.viewport }}-${{ matrix.pair }}'));
  const names = SHOTS.map((s) => s.name);
  assert.equal(new Set(names).size, names.length, 'shot names are unique');
  for (const route of ROUTES.slice(1)) {
    assert.deepEqual(route[0].steps[0], { key: 'Enter' }, 'later routes start by leaving First open');
  }
});

test('the GUT shards start without waiting for another job', () => {
  const prGut = job(read('build.yml'), 'gut');
  assert.ok(!/\n {4}needs:/.test(prGut), 'pull request shards wait for no other job');
  assert.ok(prGut.includes('bash tools/ci/changes.sh'));
  assert.ok(prGut.includes("XORIA_SKIP_LADDER: ${{ steps.changes.outputs.ai_changed != 'true' }}"));
});

test('builds find the latest tag without the whole git history', () => {
  assert.ok(read('../actions/latest-stable-version/action.yml').includes('git ls-remote --tags --refs origin'));
  for (const name of ['build-xoria.yml', 'nightly.yml']) {
    assert.ok(!read(name).includes('fetch-depth: 0'), `${name} checks out one commit`);
  }
});

test('parallel shards on one runner keep their own files, and network tests stay together', () => {
  const runner = readFileSync(new URL('../../tools/ci/run_gut_parallel.sh', import.meta.url), 'utf8');
  assert.ok(runner.includes('XDG_DATA_HOME='), 'each Godot process gets its own user:// folder');
  assert.ok(runner.includes('tools/ci/shard_tests.py "$shard" "$total"'));
  const sharder = readFileSync(new URL('../../tools/ci/shard_tests.py', import.meta.url), 'utf8');
  assert.ok(sharder.includes('units.append(network)'), 'network scripts are dealt out as one unit');
});
