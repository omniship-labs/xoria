// Picks the commit a nightly builds: the newest one on main whose tests
// passed. Used by nightly.yml. It runs no tests; it reads the results of the
// ones build.yml ran on each push to main.
//
//   - Newest commit passed: build it.
//   - Its tests are still running: wait for them, up to WAIT_MINUTES.
//   - They failed, or never ran: go back to the commit before it. The older
//     commit must have the same workflows and build scripts as this run, which
//     uses the newest ones; GitHub also refuses to tag it otherwise. If they
//     differ, the nightly stops.
//   - On the daily run, nothing is built when the last good nightly already
//     built that commit or a newer one.
//   - With UNTESTED=true (a box to tick on a run started by hand), the newest
//     commit is built whatever its tests say.
//
// Run: node tools/ci/pick_tested.mjs   (in GitHub Actions, with GH_TOKEN)
// Writes sha and should_run to GITHUB_OUTPUT.
import { execFileSync, spawnSync } from 'node:child_process';
import { appendFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

export const WAIT_MINUTES = 15;
const POLL_SECONDS = 30;
// A push's run can take a moment to show up.
const POLLS_FOR_A_RUN = 2;
const COMMITS = 20;
const SAME_FILES = ['.github', 'tools/ci', 'tools/ios'];

// passed, failed, running or none, from a commit's build.yml run on main and
// that run's jobs. Only the job "test" counts: a failed export or website
// update says nothing about the tests.
export function stateOf(run, jobs) {
  if (!run) return 'none';
  const test = jobs.find((job) => job.name === 'test');
  if (test?.conclusion === 'success') return 'passed';
  if (test?.conclusion === 'failure') return 'failed';
  return run.status === 'completed' ? 'none' : 'running';
}

// Walks from the newest commit back. Returns { sha, left } or { wait, left },
// where left lists the newer commits passed over; sha is null if none passed.
export function pick(shas, state, { polls = POLLS_FOR_A_RUN, timeUp = false } = {}) {
  const left = [];
  for (const sha of shas) {
    const now = state(sha);
    if (now === 'passed') return { sha, left };
    const starting = now === 'none' && left.length === 0 && polls < POLLS_FOR_A_RUN;
    if (!timeUp && (now === 'running' || starting)) return { wait: sha, left };
    left.push({ sha, state: now });
  }
  return { sha: null, left };
}

// The commit the last good nightly built. Its tag carries the time it was
// made, which falls inside that run. A skipped run made no tag.
export function lastBuilt(runs, tags) {
  const seconds = (iso) => iso.replace(/[-:TZ]/g, '').slice(0, 14);
  for (const run of runs) {
    for (const { name, sha } of tags) {
      const stamp = name.match(/^nightly-v.+-(\d{8})-(\d{6})$/);
      if (!stamp) continue;
      const made = stamp[1] + stamp[2];
      if (made >= seconds(run.created_at) && made <= seconds(run.updated_at)) return sha;
    }
  }
  return null;
}

const WORDS = { failed: 'its tests failed', running: 'its tests were still running', none: 'its tests never ran' };

function main() {
  const { GITHUB_REPOSITORY, GITHUB_SHA, GITHUB_EVENT_NAME, GITHUB_OUTPUT, GITHUB_STEP_SUMMARY, UNTESTED } = process.env;
  const api = (path) => JSON.parse(execFileSync('gh', ['api', `repos/${GITHUB_REPOSITORY}/${path}`], { encoding: 'utf8', maxBuffer: 1 << 28 }));
  const say = (line) => {
    console.log(line);
    if (GITHUB_STEP_SUMMARY) appendFileSync(GITHUB_STEP_SUMMARY, `${line}\n\n`);
  };
  const output = (line) => (GITHUB_OUTPUT ? appendFileSync(GITHUB_OUTPUT, `${line}\n`) : console.log(line));

  if (UNTESTED === 'true') {
    say(`Building ${GITHUB_SHA.slice(0, 7)} without checking its tests, as asked.`);
    output(`sha=${GITHUB_SHA}`);
    output('should_run=true');
    return;
  }

  const shas = api(`commits?sha=${GITHUB_SHA}&per_page=${COMMITS}`).map((commit) => commit.sha);
  const settled = new Map();
  const state = (sha) => {
    if (settled.has(sha)) return settled.get(sha);
    const run = api(`actions/workflows/build.yml/runs?head_sha=${sha}&branch=main&event=push&per_page=1`).workflow_runs[0];
    const now = stateOf(run, run ? api(`actions/runs/${run.id}/jobs?per_page=100`).jobs : []);
    if (now === 'passed' || now === 'failed') settled.set(sha, now);
    return now;
  };

  const deadline = Date.now() + WAIT_MINUTES * 60_000;
  let choice;
  for (let polls = 0; ; polls += 1) {
    choice = pick(shas, state, { polls, timeUp: Date.now() >= deadline });
    if (!choice.wait) break;
    console.log(`Waiting for the tests of ${choice.wait.slice(0, 7)}.`);
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, POLL_SECONDS * 1000);
  }

  for (const { sha, state: why } of choice.left) say(`Left out ${sha.slice(0, 7)}: ${WORDS[why]}.`);
  if (!choice.sha) {
    say(`None of the newest ${shas.length} commits passed its tests, so there is no nightly.`);
    process.exit(1);
  }
  const short = choice.sha.slice(0, 7);

  if (GITHUB_EVENT_NAME === 'schedule') {
    const runs = api('actions/workflows/nightly.yml/runs?status=success&per_page=10').workflow_runs;
    const tags = execFileSync('git', ['ls-remote', '--tags', '--refs', 'origin', 'nightly-v*'], { encoding: 'utf8' })
      .trim().split('\n').filter(Boolean)
      .map((line) => line.split('\t'))
      .map(([sha, ref]) => ({ sha, name: ref.replace('refs/tags/', '') }));
    // The App Store takes no older number either, so never go back.
    const last = shas.indexOf(lastBuilt(runs, tags));
    if (last !== -1 && last <= shas.indexOf(choice.sha)) {
      say(`The last nightly already built ${shas[last].slice(0, 7)}, so there is nothing newer to build.`);
      output('should_run=false');
      return;
    }
  }

  if (choice.sha !== GITHUB_SHA) {
    execFileSync('git', ['fetch', '--quiet', '--depth=1', 'origin', choice.sha, GITHUB_SHA], { stdio: 'inherit' });
    const same = spawnSync('git', ['diff', '--quiet', choice.sha, GITHUB_SHA, '--', ...SAME_FILES], { stdio: 'inherit' });
    if (same.status !== 0) {
      say(`${short} is the newest commit that passed its tests, but the build steps have changed since, so there is no nightly. Get main's tests passing, then run it again.`);
      process.exit(1);
    }
  }
  say(`Building ${short}, the newest commit on main that passed its tests.`);
  output(`sha=${choice.sha}`);
  output('should_run=true');
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main();
