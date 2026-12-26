// The build number every build of a commit shows, such as 600333 in
// "0.2.0 (600333)": 600000 plus the number of commits on main up to it. Main
// gets one commit per merged pull request, so the number goes up by one with
// each merge, and the same number means the same code. It starts at 600000
// because the App Store only takes a higher number than the last one, and the
// last one counted another way was 515601.
//
// The App Store takes each number once. When a commit is sent to it again (a
// nightly run twice, or a stable release of a commit a nightly already sent),
// --upload adds .1, then .2. A nightly's Apple build number also carries a
// third part (nightlyForm), which Apple reads as the same number.
//
// Run: node tools/ci/build_number.mjs <commit> [--upload]   (with GH_TOKEN)
// Prints the number.
import { execFileSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';

export const START = 600_000;

// Reads the count from a GitHub reply that lists one commit per page: the
// number of the last page. No link to a last page means a single commit.
export function countOf(headers) {
  const last = headers.match(/^link:.*[?&]page=(\d+)[^>]*>; rel="last"/im);
  return last ? Number(last[1]) : 1;
}

// How a nightly's Apple build is numbered: 600333.0.0, or 600333.1.0 when sent
// again (build-xoria.yml).
export function nightlyForm(number) {
  return number.includes('.') ? `${number}.0` : `${number}.0.0`;
}

// The first of 600333, 600333.1, 600333.2 and so on that hasn't been sent.
// sent: how many nightlies published this commit; used(number): whether a run
// built an iPhone app with that number, published or not.
export function unused(number, sent, used) {
  for (let again = sent; ; again += 1) {
    const candidate = again === 0 ? String(number) : `${number}.${again}`;
    if (!used(candidate)) return candidate;
  }
}

function main() {
  const [sha, flag] = process.argv.slice(2);
  const gh = (...args) => execFileSync('gh', ['api', ...args], { encoding: 'utf8', maxBuffer: 1 << 28 });
  const repo = `repos/${process.env.GITHUB_REPOSITORY}`;
  const number = START + countOf(gh('--include', `${repo}/commits?sha=${sha}&per_page=1`).split(/\r?\n\r?\n/)[0]);
  if (flag !== '--upload') {
    console.log(number);
    return;
  }
  const sent = execFileSync('git', ['ls-remote', '--tags', '--refs', 'origin', 'nightly-v*'], { encoding: 'utf8' })
    .split('\n').filter((line) => line.startsWith(sha)).length;
  // testflight-iphone names this artifact by the build number.
  const built = (name) => JSON.parse(gh(`${repo}/actions/artifacts?name=xoria-ios-dsyms-${name}&per_page=1`)).total_count > 0;
  const used = (candidate) => built(candidate) || built(nightlyForm(candidate));
  console.log(unused(number, sent, used));
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main();
