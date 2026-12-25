// The time a nightly puts in its version, in seconds since 1970: when its
// commit reached main. build-xoria.yml writes it as the build number, such as
// "0.2.0 (20261224.1839)", and the web build of the same commit does the same,
// so both show the same version.
//
// The stores refuse a number that isn't higher than the last one, so when the
// commit is older than the last nightly's number (the same commit built twice,
// say), the nightly takes the current time instead.
//
// Run: node tools/ci/build_time.mjs <commit>   (in GitHub Actions, with GH_TOKEN)
// Prints the time.
import { execFileSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';

const minute = (time) => Math.floor(new Date(time) / 60_000);

// lastTaken: when the last nightly that took a number did so, or null.
export function buildTime(committed, lastTaken, now) {
  const time = lastTaken && minute(committed) <= minute(lastTaken) ? now : committed;
  return Math.floor(new Date(time) / 1000);
}

// When a nightly run took its number, no earlier than it did; null when it
// took none.
export function takenAt(jobs, name) {
  const stamp = jobs.find((job) => job.name === name);
  return stamp?.conclusion === 'success' ? stamp.completed_at : null;
}

function main() {
  const { GITHUB_REPOSITORY, GITHUB_RUN_ID } = process.env;
  const api = (path) => JSON.parse(execFileSync('gh', ['api', `repos/${GITHUB_REPOSITORY}/${path}`], { encoding: 'utf8', maxBuffer: 1 << 28 }));
  const committed = api(`commits/${process.argv[2]}`).commit.committer.date;
  let last = null;
  for (const run of api('actions/workflows/nightly.yml/runs?per_page=10').workflow_runs) {
    if (String(run.id) === GITHUB_RUN_ID) continue;
    last = takenAt(api(`actions/runs/${run.id}/jobs?per_page=100`).jobs, 'Pick the nightly version');
    if (last) break;
  }
  console.log(buildTime(committed, last, Date.now()));
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main();
