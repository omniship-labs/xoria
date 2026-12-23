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

const shardCommand = 'python3 tools/ci/shard_tests.py ${{ matrix.shard }} 6';
const shardList = 'shard: [0, 1, 2, 3, 4, 5]';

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

for (const caller of ['nightly.yml', 'release.yml']) {
  test(`${caller} builds the Play bundle and hands google-play the key it was signed with`, () => {
    const text = read(caller);
    assert.ok(job(text, 'build').includes('play-bundle: true'));
    const play = job(text, 'google-play');
    assert.ok(play.includes("needs.build.outputs.play-uploaded == 'true'"));
    assert.ok(play.includes("needs.build.outputs.tested == 'true'"), 'waits for the tests');
    assert.ok(play.includes('signing: ${{ needs.build.outputs.android-signing }}'));
    assert.ok(play.includes('track: internal'), 'testers only, never production');
  });
}

test('the Play bundle stays off the Releases page, in its own artifact', () => {
  const reusable = read('build-xoria.yml');
  const exp = job(reusable, 'export');
  assert.ok(exp.includes('--export-release "Android Play" build/android/Xoria.aab'));
  assert.ok(exp.includes('--install-android-build-template'));
  assert.ok(exp.includes('name: xoria-${{ inputs.channel }}-play'));
  assert.ok(!/cp build\/android\/Xoria\.aab "dist\//.test(exp), 'the .aab never goes in dist/');
  assert.ok(reusable.includes('android-signing: ${{ steps.android.outputs.kind }}'));
});

test('google-play uploads only with its secret and a bundle signed by the release key', () => {
  const upload = job(read('google-play.yml'), 'upload');
  assert.ok(upload.includes('[ "$SIGNING" != "release key" ]'));
  assert.ok(upload.includes('*"Xoria test build"*'), 'refuses the throwaway key by its certificate too');
  const gated = upload.split('\n      - ').slice(2);
  assert.ok(gated.length >= 4);
  for (const step of gated) {
    assert.ok(step.includes("if: steps.ready.outputs.ready == 'true'"), `gated: ${step.split('\n')[0]}`);
  }
});

test('pull requests build the Play bundle only when the Android build could change', () => {
  const phones = job(read('build.yml'), 'phones');
  assert.ok(phones.includes("play-bundle: ${{ needs.changes.outputs.android_changed == 'true' }}"));
});

test('testflight compiles the Xcode project even without App Store Connect secrets', () => {
  const upload = job(read('testflight.yml'), 'upload');
  assert.ok(upload.includes("if: steps.secrets.outputs.ready != 'true'"));
  assert.ok(upload.includes('CODE_SIGNING_ALLOWED=NO build'));
});

test('the visual tests run one capture job per route', async () => {
  const { ROUTES, SHOTS } = await import('../visual/shots.mjs');
  const capture = job(read('visual.yml'), 'capture');
  const routes = ROUTES.map((_, i) => i).join(', ');
  assert.ok(capture.includes(`route: [${routes}]`), `visual.yml lists routes ${routes}`);
  assert.ok(capture.includes('XORIA_ROUTE: ${{ matrix.route }}'));
  assert.ok(capture.includes('max-parallel: 12'), 'leaves runners for the GUT shards on the free plan');
  assert.ok(capture.includes('visual-screenshots-${{ matrix.variant }}-${{ matrix.viewport }}-${{ matrix.route }}'));
  const names = SHOTS.map((s) => s.name);
  assert.equal(new Set(names).size, names.length, 'shot names are unique');
  for (const route of ROUTES.slice(1)) {
    assert.deepEqual(route[0].steps[0], { key: 'Escape' }, 'later routes start by skipping the first game');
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

test('the compare job publishes diff images without downloading the branch', () => {
  const compare = job(read('visual.yml'), 'compare');
  assert.ok(compare.includes('bash tests/visual/publish_diffs.sh'));
  assert.ok(!compare.includes('git fetch'), 'no fetch of visual-diffs');
  const script = readFileSync(new URL('../visual/publish_diffs.sh', import.meta.url), 'utf8');
  assert.ok(script.includes('base_tree'), 'builds on the current tree');
  assert.ok(script.includes('-F force=false'), 'never forces the branch');
});

test('the visual tests run only for changes that can alter the picture', () => {
  const text = read('visual.yml');
  const on = text.slice(text.indexOf('\non:'), text.indexOf('\nconcurrency:'));
  for (const path of ["'game/**'", "'assets/**'", "'core/**'", "'!core/ai/**'", "'tests/visual/**'"]) {
    assert.ok(on.includes(`- ${path}`), `visual.yml paths has ${path}`);
  }
  assert.ok(!on.includes('paths-ignore'), 'one list of paths, not two');
});

test('pull requests reuse main\'s screenshots of their base when they exist', () => {
  const text = read('visual.yml');
  const on = text.slice(text.indexOf('\non:'), text.indexOf('\nconcurrency:'));
  assert.ok(/\n {2}push:\n {4}branches: \[main\]/.test(on), 'main pushes run to fill the cache');
  const plan = job(text, 'plan');
  assert.ok(plan.includes("hashFiles('tests/visual/**')"), 'key changes with the visual tests');
  assert.ok(plan.includes('github.event.pull_request.base.sha || github.sha'));
  assert.ok(plan.includes('lookup-only: true'));
  assert.ok(job(text, 'build-base').includes("needs.plan.outputs.reuse != 'true'"));
  assert.ok(job(text, 'capture').includes('variant: ${{ fromJSON(needs.plan.outputs.variants) }}'));
  const save = job(text, 'save-base');
  assert.ok(save.includes("github.event_name == 'push'") && save.includes('actions/cache/save@'));
  const compare = job(text, 'compare');
  assert.ok(compare.includes('actions/cache/restore@') && compare.includes("github.event_name == 'pull_request'"));
  for (const body of [save, compare]) {
    assert.ok(body.includes('path: visual-base') && body.includes('key: ${{ needs.plan.outputs.key }}'), 'save and restore use the same path and key');
  }
});
