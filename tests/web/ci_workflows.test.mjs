// Guards for the CI pipeline: stable builds test the way pull requests do
// (sharded GUT, alongside the exports) and never publish before every test
// passed; nightly leaves the tests to build.yml, which runs them on main; the
// visual tests run one job per route.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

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

test('pull requests, main and stable releases run the same tests, written once', () => {
  const tests = read('tests.yml');
  const gut = job(tests, 'gut');
  assert.ok(gut.includes(shardCommand));
  assert.ok(gut.includes(shardList));
  for (const step of ['export_theme.mjs --check', 'node --test tests/web/*.test.mjs', 'npm test']) {
    assert.ok(job(tests, 'checks').includes(step), `checks has ${step}`);
  }
  assert.ok(job(tests, 'xoriakit').includes('swift test'));
  for (const caller of ['build.yml', 'release.yml']) {
    assert.ok(job(read(caller), 'tests').includes('uses: ./.github/workflows/tests.yml'), caller);
  }
  for (const other of ['build.yml', 'build-xoria.yml', 'release.yml', 'nightly.yml']) {
    assert.ok(!read(other).includes('shard_tests.py'), `${other} has no copy of the tests`);
  }
});

test('the required test check only gathers results', () => {
  const required = job(read('build.yml'), 'test');
  assert.ok(required.includes('needs: tests'));
  assert.ok(required.includes('!cancelled()'), 'reports a failure instead of being skipped');
  assert.ok(required.includes('test "$TESTS_RESULT" = success'));
  assert.ok(!required.includes('actions/checkout'), 'runs no tests itself');
});

test('exports run alongside the tests', () => {
  assert.ok(!/\n {4}needs:/.test(job(read('build-xoria.yml'), 'export')), 'export waits for nothing');
  assert.ok(job(read('release.yml'), 'build').includes('needs: prepare\n'), 'a release exports while it tests');
});

test('the Godot version is set in one place', () => {
  assert.match(read('../actions/setup-godot/action.yml'), /default: '\d+\.\d+(\.\d+)?'/);
  for (const name of ['build.yml', 'build-xoria.yml', 'tests.yml', 'visual.yml']) {
    assert.ok(!/GODOT_VERSION|version: ["']?4\./.test(read(name)), name);
  }
});

for (const caller of ['nightly.yml', 'release.yml']) {
  const tests = caller === 'release.yml';
  test(`${caller} publishes only after ${tests ? 'every test passed' : 'the files are built, and runs no tests'}`, () => {
    const text = read(caller);
    // testflight.yml compiles the Xcode project, so no second macOS job.
    assert.ok(job(text, 'build').includes('ios-check: false'));
    assert.equal(text.includes('uses: ./.github/workflows/tests.yml'), tests);
    for (const name of ['publish', 'testflight']) {
      const body = job(text, name);
      assert.ok(body.includes("needs.build.outputs.uploaded == 'true'"), `${name} waits for the files`);
      assert.equal(body.includes("needs.tests.result == 'success'"), tests, `${name} and the tests`);
      if (tests) assert.match(body, /needs: \[prepare, tests, build/);
    }
  });
}

for (const caller of ['nightly.yml', 'release.yml']) {
  test(`${caller} builds the Play bundle and hands google-play the key it was signed with`, () => {
    const text = read(caller);
    assert.ok(job(text, 'build').includes('play-bundle: true'));
    const play = job(text, 'google-play');
    assert.ok(play.includes("needs.build.outputs.play-uploaded == 'true'"));
    // Like testflight: release waits for its tests job; nightly runs none,
    // so waiting for one there would stop the upload.
    assert.equal(play.includes("needs.tests.result == 'success'"), caller === 'release.yml');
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
  const upload = readFileSync(new URL('../../.github/actions/testflight-iphone/action.yml', import.meta.url), 'utf8');
  assert.ok(upload.includes("if: steps.secrets.outputs.ready != 'true'"));
  assert.ok(upload.includes('ios_xcode.sh build-unsigned ios'));
  const script = readFileSync(new URL('../../tools/ci/ios_xcode.sh', import.meta.url), 'utf8');
  assert.ok(script.includes('CODE_SIGNING_ALLOWED=NO build'));
  assert.ok(script.includes('set -euo pipefail'), 'a failed build is not hidden by tail');
});

test('the iPhone app is built with a finished Xcode of 27.1 or later, so it fills iPhone Duo', () => {
  assert.ok(job(read('build-xoria.yml'), 'ios-check').includes('runs-on: xcode-27'));
  assert.ok(job(read('testflight.yml'), 'apple').includes('runs-on: xcode-27'));
  const script = new URL('../../tools/ci/ios_xcode.sh', import.meta.url).pathname;
  // Runs use-newest on a folder of made-up Xcodes, with a sudo that only
  // writes down what it was asked.
  const pick = (names, links = {}) => {
    const dir = mkdtempSync(join(tmpdir(), 'xcodes-'));
    const bin = mkdtempSync(join(tmpdir(), 'bin-'));
    for (const n of names) mkdirSync(join(dir, n));
    for (const [from, to] of Object.entries(links)) symlinkSync(join(dir, to), join(dir, from));
    writeFileSync(join(bin, 'sudo'), `#!/bin/sh\necho "$@" > "${bin}/asked"\n`, { mode: 0o755 });
    execFileSync('bash', [script, 'use-newest'], {
      env: { ...process.env, PATH: `${bin}:${process.env.PATH}`, XCODE_APPS: dir, GITHUB_STEP_SUMMARY: join(bin, 'summary') },
      stdio: 'pipe',
    });
    return readFileSync(join(bin, 'asked'), 'utf8').trim().split('/').pop();
  };
  assert.equal(
    pick(['Xcode_27.app', 'Xcode_27.1.app', 'Xcode_27.2.app', 'Xcode_27.3_Release_Candidate.app'],
      { 'Xcode_27.3.app': 'Xcode_27.3_Release_Candidate.app', 'Xcode_27.0.app': 'Xcode_27.app' }),
    'Xcode_27.2.app', 'passes over a release candidate, by its own name and by a link');
  assert.equal(pick(['Xcode_27.1.app']), 'Xcode_27.1.app');
  assert.throws(() => pick(['Xcode_26.6.app', 'Xcode_27.app']), 'too old for iPhone Duo');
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
  const prGut = job(read('tests.yml'), 'gut');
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

test('closing a pull request cancels its checks and starts none', () => {
  const build = read('build.yml');
  assert.ok(build.includes('types: [opened, synchronize, reopened, closed]'));
  // A merged PR's closed event has the base branch as its ref, so by number.
  assert.ok(build.includes('group: build-${{ github.event.pull_request.number || github.ref }}'));
  assert.ok(build.includes("cancel-in-progress: ${{ github.event_name == 'pull_request' }}"), 'main finishes its run');
  for (const name of ['changes', 'tests', 'test']) {
    assert.ok(job(build, name).includes("github.event.action != 'closed'"), name);
  }
  for (const name of ['web', 'phones']) assert.ok(job(build, name).includes('needs: changes'), name);
  const visual = read('visual.yml');
  assert.ok(visual.includes('group: visual-${{ github.event.pull_request.number || github.ref }}'));
  assert.ok(job(visual, 'plan').includes("github.event.action != 'closed'"));
});

test('pull requests build the web version once', () => {
  const build = read('build.yml');
  assert.ok(job(build, 'web').includes("github.event_name != 'pull_request'"));
  assert.ok(job(build, 'phones').includes('targets: phones'));
  // phones exports the web build whatever its targets.
  assert.ok(/\n {10}export_one Web /.test(read('build-xoria.yml')));
  assert.ok(job(build, 'pages').includes('needs: [test, web]'), 'the site never waits for the phone builds');
});

test('pull requests take screenshots only with the screenshots label', () => {
  const text = read('visual.yml');
  assert.ok(text.includes('types: [opened, synchronize, reopened, labeled, closed]'));
  const plan = job(text, 'plan');
  assert.ok(plan.includes("github.event_name != 'pull_request' ||"), 'main always takes its own');
  assert.ok(plan.includes("contains(github.event.pull_request.labels.*.name, 'screenshots')"));
  // Every other job stops when plan is skipped.
  for (const name of ['build-base', 'build-head']) assert.ok(job(text, name).includes('needs: plan'), name);
  for (const name of ['capture', 'compare']) assert.ok(job(text, name).includes("needs.plan.result == 'success'"), name);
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

test('a push to main tests everything but leaves the iPhone compile and the Play bundle to pull requests and the nightly', () => {
  const script = new URL('../../tools/ci/changes.sh', import.meta.url).pathname;
  const run = (event) => {
    const out = join(mkdtempSync(join(tmpdir(), 'changes-')), 'output');
    execFileSync('bash', [script], { env: { PATH: process.env.PATH, GITHUB_EVENT_NAME: event, GITHUB_OUTPUT: out } });
    return readFileSync(out, 'utf8').trim().split('\n');
  };
  assert.deepEqual(run('push'), ['docs_only=false', 'ai_changed=true', 'ios_changed=false', 'android_changed=false']);
  assert.deepEqual(run('workflow_dispatch'), ['docs_only=false', 'ai_changed=true', 'ios_changed=true', 'android_changed=true']);
});

test('the website can be deployed again when a run is tried again', () => {
  const pages = read('pages.yml');
  const assemble = job(pages, 'assemble');
  // An earlier attempt's files stay with the run, and deploy-pages refuses two
  // with one name.
  assert.ok(assemble.includes('artifact=github-pages-$GITHUB_RUN_ATTEMPT'), 'each attempt names its own site');
  assert.ok(assemble.includes('artifact: ${{ steps.name.outputs.artifact }}'));
  assert.ok(assemble.includes('name: ${{ steps.name.outputs.artifact }}'));
  // The deploy may run again without assemble, so it takes the name from there.
  assert.ok(job(pages, 'deploy').includes('artifact_name: ${{ needs.assemble.outputs.artifact }}'));
});
