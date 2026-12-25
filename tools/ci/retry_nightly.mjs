// Decides whether a finished nightly should be tried again because GitHub had
// no free Mac machine for one of its jobs. Used by nightly-retry.yml.
//
// GitHub cancels a job after about 15 minutes in the queue when no hosted
// macOS machine is free. Such a job never got a runner and ran no steps, which
// tells it apart from a job that really failed or that someone stopped.
//
// Run: node tools/ci/retry_nightly.mjs <run.json> <jobs.json> <runs.json>
//   run.json   the finished run
//   jobs.json  its jobs, latest attempt only
//   runs.json  recent runs of the same workflow
// Prints {"retry": true|false, "reason": "..."}.
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

// Each attempt waits about 15 minutes, so 20 cover about five hours. A shortage
// can outlast an hour and a half; waiting in the queue costs nothing.
export const MAX_ATTEMPTS = 20;

export function neverStarted(job) {
  return job.conclusion === 'cancelled' && !job.runner_id && (job.steps ?? []).length === 0;
}

export function decide(run, jobs, runs) {
  // A run that a newer nightly replaced, or that someone stopped, ends as
  // cancelled, not failure.
  if (run.conclusion !== 'failure') return { retry: false, reason: `The nightly ended as ${run.conclusion}.` };
  const waiting = jobs.filter(neverStarted).map((job) => job.name);
  if (waiting.length === 0) return { retry: false, reason: 'Every job got a machine, so this is a real failure.' };
  if (run.run_attempt >= MAX_ATTEMPTS) {
    return { retry: false, reason: `Still no machine after ${run.run_attempt} attempts for: ${waiting.join(', ')}.` };
  }
  // Nightlies share one concurrency group: trying an old one again would stop
  // a newer one.
  if (runs.some((other) => other.run_number > run.run_number)) {
    return { retry: false, reason: 'A newer nightly has started since.' };
  }
  return { retry: true, reason: `No machine was free for: ${waiting.join(', ')}.` };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [run, jobs, runs] = process.argv.slice(2).map((path) => JSON.parse(readFileSync(path, 'utf8')));
  console.log(JSON.stringify(decide(run, jobs.jobs, runs.workflow_runs)));
}
