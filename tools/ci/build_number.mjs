// The build number a nightly gives its phone and Mac builds: the minutes from
// 2026-01-01 to the moment its commit reached main. The web build of the same
// commit counts the same way (build-xoria.yml), so both show the same version,
// such as "0.2.0 (515600)".
//
// The stores refuse a number that isn't higher than the last one, so when the
// commit is older than the last nightly's number (the same commit built twice,
// say), the nightly takes the current minute instead.
//
// Run: node tools/ci/build_number.mjs <commit>   (in GitHub Actions, with GH_TOKEN)
// Prints the number.
import { execFileSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';

export const minutes = (time) => Math.floor((new Date(time) - Date.UTC(2026, 0, 1)) / 60_000);

// lastTaken: when the last nightly that took a number did so, or null.
export function buildNumber(committed, lastTaken, now) {
  if (lastTaken && minutes(committed) <= minutes(lastTaken)) return minutes(now);
  return minutes(committed);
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
  console.log(buildNumber(committed, last, Date.now()));
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main();
