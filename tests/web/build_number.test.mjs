// Every build of a commit shows the same number, one higher per merge.
// Run: node --test tests/web/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { START, countOf, unused, nightlyForm } from '../../tools/ci/build_number.mjs';

const read = (name) => readFileSync(new URL(`../../.github/workflows/${name}`, import.meta.url), 'utf8');
const build = read('build-xoria.yml');

test('the number counts the commits, from above the old numbers', () => {
  assert.ok(START > 515601);
  const page = (n, rel) => `<https://api.github.com/repositories/1/commits?sha=abc&per_page=1&page=${n}>; rel="${rel}"`;
  assert.equal(countOf(`HTTP/2.0 200 OK\r\nLink: ${page(2, 'next')}, ${page(333, 'last')}\r\nX-A: b`), 333);
  assert.equal(countOf('HTTP/2.0 200 OK\r\nX-A: b'), 1);
});

test('a commit sent to the App Store again gets a new number', () => {
  const taken = new Set(['600333', '600333.1']);
  const used = (number) => taken.has(number);
  assert.equal(unused(600334, 0, used), '600334');
  assert.equal(unused(600333, 0, used), '600333.2', 'an upload whose nightly was never published counts');
  assert.equal(unused(600335, 1, used), '600335.1', 'so does a nightly without an iPhone build');
});

test('the artifact it looks for is the one the iPhone upload makes', () => {
  const upload = read('../actions/testflight-iphone/action.yml');
  assert.ok(upload.includes('name: xoria-ios-dsyms-${{ steps.dsyms.outputs.build }}'));
});

test('nightly and stable ask for a number the App Store can take, and pass it on', () => {
  for (const [name, job] of [['nightly.yml', 'stamp'], ['release.yml', 'prepare']]) {
    const text = read(name);
    assert.match(text, /build_number\.mjs "\$\w+" --upload/, name);
    assert.ok(text.includes(`build-number: \${{ needs.${job}.outputs.build }}`), name);
  }
});

// Runs the build's own version lines, with git and node answering for it.
function resolve(env) {
  const start = build.indexOf('          CODE="${NUMBER:-');
  const script = `git() { case "$*" in *--short*) echo ab12cd3;; *) echo ab12cd3ef;; esac; }; node() { echo 600333; }
${build.slice(start, build.indexOf('          echo "version=', start))}
echo "$VERSION $CODE"`;
  const out = execFileSync('bash', ['-e', '-c', script], { encoding: 'utf8', env: { PATH: process.env.PATH, PROJECT_DIR: '.', BASE: '0.2.0', GIVEN: '', NUMBER: '', PR: '', ...env } });
  return out.trim().split(' ');
}

test("main's builds carry the number, a pull request's its own name", () => {
  assert.deepEqual(resolve({}), ['0.2.0-dev.600333', '600333']);
  assert.deepEqual(resolve({ GIVEN: '0.2.0-nightly.600333.1', NUMBER: '600333.1' }), ['0.2.0-nightly.600333.1', '600333.1']);
  assert.equal(resolve({ PR: '610' })[0], '0.2.0-pr.610.ab12cd3');
  const about = build.slice(build.indexOf('- name: Stamp the build number for About'));
  assert.ok(about.slice(0, about.indexOf('run: |')).includes("if: github.event_name != 'pull_request'"));
});

test('every build stamps the number, and Android gets it whole', () => {
  const step = build.slice(build.indexOf('- name: Stamp phone build numbers'));
  assert.ok(!step.slice(0, step.indexOf('run: |')).includes('if:'), 'the website too');
  assert.ok(step.includes('version\\/code=${CODE%%.*}/'), 'the first part only, of one, two or three');
});

test('a nightly carries its Apple number to three parts', () => {
  assert.equal(nightlyForm('600333'), '600333.0.0');
  assert.equal(nightlyForm('600333.1'), '600333.1.0');
});

test('only the Apple number is marked, and after About is stamped', () => {
  const about = build.indexOf('- name: Stamp the build number for About');
  const mark = build.indexOf("- name: Mark a nightly's Apple build number");
  assert.ok(about !== -1 && mark > about);
  assert.ok(build.slice(mark, mark + 600).includes("if: inputs.channel == 'nightly'"));
});
