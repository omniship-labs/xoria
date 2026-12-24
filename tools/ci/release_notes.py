#!/usr/bin/env python3
"""Release notes for testers, from the pull requests merged between two builds.

    release_notes.py PREVIOUS HEAD [--repo owner/name] [--markdown] [--max N]

Lists the pull requests merged on main between PREVIOUS (the last build's
commit or tag) and HEAD, first parent only, so each squash-merged pull
request is one line. Each pull request's "For testers" section gives its
lines:

    ## For testers

    - What changed: Waterfalls now look like falling water.
    - What to test: Fly to Cliff falls and watch the water from close up.

"Nothing" in that section leaves the pull request out. A pull request
without the section shows its title as what changed, and a hint picked from
the folders it changed as what to test. One that only changed builds,
tests or documentation is counted in a closing line instead.

Plain text (the default) is for TestFlight's What to Test, which takes at
most 4,000 characters; --markdown is for the GitHub release body and links
each pull request. Pull request bodies come from the GitHub API through gh
when GH_TOKEN is set; without it every pull request is read from its title
and files alone. Never fails the build: on any git or API error it writes
what it has.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from dataclasses import dataclass, field

TESTFLIGHT_LIMIT = 4000

# Files that never change what a tester sees.
INTERNAL = re.compile(
    r"^(\.github/|docs/|site/|tests/|tools/ci/|tools/theme/|tools/web/"
    r"|README\.md|CONTRIBUTING\.md|AGENTS\.md|LICENSE|LICENSING\.md|SECURITY\.md"
    r"|\.gitignore|\.gitattributes)|\.md$|\.uid$"
)

LAND_DIRS = re.compile(r"^(?:art/lands|assets/art|game/world/lands)/([a-z_]+)/")
# The lands, read from art/lands/ when the script runs in the repository.
LANDS = {"blossom_hills", "cliff_falls", "jungle_falls", "pine_wood", "pirate_cove",
         "rust_wastes", "snowy_ridge", "standing_stones", "village_green"}

# (pattern, hint), first match per file wins. Hints are written for testers.
AREAS = [
    (re.compile(r"^(assets/audio|art/audio|game/audio)/"),
     "Play with the sound on and listen for anything missing, too loud or cut off."),
    (re.compile(r"^core/ai/"),
     "Play the computer at a few levels and check its moves make sense."),
    (re.compile(r"^(net|server)/"),
     "Play a friend, online and nearby, and check the game stays in step."),
    (re.compile(r"^(ios|tools/ios|native|tools/widgets)/"),
     "On iPhone, check the widgets, the App Clip and the iMessage game still open."),
    (re.compile(r"^game/(photo|camera|input)/"),
     "Fly around in Explore, take a photo and check the camera moves smoothly."),
    (re.compile(r"^game/villagers/|^art/villagers/"),
     "Watch the villagers and animals for a while in a few lands."),
    (re.compile(r"^game/ui/|^assets/ui/"),
     "Go through the menus in the Light and Dark themes and at a large text size."),
    (re.compile(r"^(core|game/play|game/marks)/|^game/[a-z_]+\.gd$"),
     "Play a full game from the title screen to the end."),
    (re.compile(r"^(game/world|assets/art|art)/"),
     "Fly across the world and look for anything broken or out of place."),
]

TRAILING_REFS = re.compile(r"(\s*\(#\d+\))+\s*$")


@dataclass
class Change:
    title: str
    number: int | None
    files: list[str] = field(default_factory=list)
    changed: list[str] = field(default_factory=list)
    to_test: list[str] = field(default_factory=list)
    skip: bool = False

    @property
    def internal(self) -> bool:
        if self.changed or self.to_test:
            return False
        return bool(self.files) and all(INTERNAL.search(f) for f in self.files)


def pr_number(subject: str) -> int | None:
    """The pull request is the last (#N) on a squash merge's subject."""
    found = re.findall(r"\(#(\d+)\)", subject)
    return int(found[-1]) if found else None


def clean_title(subject: str) -> str:
    title = TRAILING_REFS.sub("", subject).strip()
    title = re.sub(r"^[A-Za-z]+(\([^)]*\))?!?:\s+", "", title) if re.match(
        r"^(feat|fix|chore|docs|refactor|perf|test|ci|build|style)\b", title) else title
    return capitalise(title)


def parse_testers_section(body: str | None) -> tuple[list[str], list[str], bool]:
    """Returns (what changed, what to test, nothing for testers)."""
    if not body:
        return [], [], False
    body = re.sub(r"<!--.*?-->", "", body, flags=re.S)
    match = re.search(r"^#{2,3}\s*For testers\s*$(.*?)(?=^#{1,3}\s|\Z)", body, re.M | re.S | re.I)
    if not match:
        return [], [], False
    section = match.group(1).strip()
    if re.fullmatch(r"[-*\s]*(nothing|none|n/?a)\b.*", section, re.I | re.S):
        return [], [], True
    changed, to_test = [], []
    for raw in section.splitlines():
        line = re.sub(r"^\s*[-*]\s*", "", raw).strip()
        m = re.match(r"what (changed|to test)\s*:\s*(.+)", line, re.I)
        if not m or re.fullmatch(r"(nothing|none|n/?a)\.?", m.group(2).strip(), re.I):
            continue
        (changed if m.group(1).lower() == "changed" else to_test).append(m.group(2).strip())
    return changed, to_test, False


def land_name(slug: str) -> str:
    return slug.replace("_", " ").capitalize()


def area_hints(files: list[str], lands: set[str] = LANDS) -> list[str]:
    hints: list[str] = []
    names: list[str] = []
    for f in files:
        if INTERNAL.search(f):
            continue
        land = LAND_DIRS.match(f)
        if land and land.group(1) in lands:
            name = land_name(land.group(1))
            if name not in names:
                names.append(name)
            continue
        for pattern, hint in AREAS:
            if pattern.search(f):
                if hint not in hints:
                    hints.append(hint)
                break
    land_hints = [f"Fly to {name} and look around it, up close and from high up." for name in names]
    return land_hints + hints


def git(*args: str) -> str:
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout


def list_commits(previous: str, head: str) -> list[tuple[str, str]]:
    out = git("log", "--first-parent", "--reverse", "--format=%H%x00%s", f"{previous}..{head}")
    return [tuple(line.split("\x00", 1)) for line in out.splitlines() if "\x00" in line]


def commit_files(sha: str) -> list[str]:
    return [f for f in git("diff-tree", "--no-commit-id", "--name-only", "-r", "-m", "--first-parent", sha).splitlines() if f]


def fetch_body(repo: str, number: int) -> str | None:
    if not os.environ.get("GH_TOKEN") or not repo:
        return None
    try:
        out = subprocess.run(["gh", "api", f"repos/{repo}/pulls/{number}"],
                             check=True, capture_output=True, text=True, timeout=30).stdout
        return json.loads(out).get("body")
    except (subprocess.SubprocessError, OSError, ValueError):
        return None


def build_changes(commits, files_of, body_of) -> list[Change]:
    changes = []
    for sha, subject in commits:
        number = pr_number(subject)
        change = Change(title=clean_title(subject), number=number, files=files_of(sha))
        body = body_of(number) if number else None
        change.changed, change.to_test, change.skip = parse_testers_section(body)
        changes.append(change)
    return changes


def render(changes: list[Change], repo: str = "", markdown: bool = False,
           limit: int | None = TESTFLIGHT_LIMIT) -> str:
    shown = [c for c in changes if not c.skip and not c.internal]
    hidden = sum(1 for c in changes if not c.skip and c.internal)

    def ref(c: Change) -> str:
        if markdown and c.number:
            return f" ([#{c.number}](https://github.com/{repo}/pull/{c.number}))" if repo else f" (#{c.number})"
        return ""

    new_lines: list[str] = []
    test_lines: list[str] = []
    for c in shown:
        for text in (c.changed or [c.title]):
            new_lines.append(f"- {end_sentence(text)}{ref(c)}")
        if c.to_test:
            test_lines += [f"- {end_sentence(t)}" for t in c.to_test]
    hints = []
    for c in shown:
        if not c.to_test:
            hints += [h for h in area_hints(c.files) if h not in hints]
    test_lines += [f"- {h}" for h in hints if f"- {h}" not in test_lines]

    head_new, head_test = ("## What's new", "## What to test") if markdown else ("What's new", "What to test")
    if not shown:
        new_lines = ["- No changes you can see since the last build."]
        test_lines = test_lines or ["- Play a game and check nothing has broken."]
    elif not test_lines:
        test_lines = ["- Play a game and check nothing has broken."]
    tail = []
    if hidden:
        tail = ["", f"Also {hidden} change{'s' if hidden != 1 else ''} to builds, tests or documentation."]

    def assemble(new: list[str], test: list[str], dropped: int) -> str:
        extra = [f"- And {dropped} earlier change{'s' if dropped != 1 else ''}."] if dropped else []
        return "\n".join([head_new, "", *new, *extra, "", head_test, "", *test, *tail]).strip() + "\n"

    text = assemble(new_lines, test_lines, 0)
    if limit is None or len(text) <= limit:
        return text
    # Too long for TestFlight: keep the newest changes and the first test lines.
    new, test, dropped = list(new_lines), list(test_lines), 0
    while len(assemble(new, test, dropped)) > limit and (len(new) > 3 or len(test) > 3):
        if len(new) >= len(test) and len(new) > 3:
            new.pop(0)
            dropped += 1
        else:
            test.pop()
    text = assemble(new, test, dropped)
    return text[: limit - 2].rstrip() + "\n" if len(text) > limit else text


def capitalise(text: str) -> str:
    """Upper-cases the first letter, but leaves names like iMessage alone."""
    if len(text) > 1 and text[0].islower() and text[1].isupper():
        return text
    return text[:1].upper() + text[1:]


def end_sentence(text: str) -> str:
    text = capitalise(text.strip())
    return text if text[-1:] in ".!?" else text + "."


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("previous", help="the last build's commit or tag (empty: the first commit)")
    parser.add_argument("head")
    parser.add_argument("--repo", default=os.environ.get("GITHUB_REPOSITORY", ""))
    parser.add_argument("--markdown", action="store_true")
    parser.add_argument("--max", type=int, default=TESTFLIGHT_LIMIT, help="character limit (0: none)")
    args = parser.parse_args(argv)
    try:
        previous = args.previous or git("rev-list", "--max-parents=0", args.head).split()[0]
        commits = list_commits(previous, args.head)
    except (subprocess.CalledProcessError, OSError, IndexError) as error:
        print(f"::warning::Could not list the changes since {args.previous}: {error}", file=sys.stderr)
        commits = []

    def files_of(sha: str) -> list[str]:
        try:
            return commit_files(sha)
        except (subprocess.CalledProcessError, OSError):
            return []

    lands_dir = os.path.join(os.getcwd(), "art", "lands")
    if os.path.isdir(lands_dir):
        LANDS.update(d for d in os.listdir(lands_dir) if os.path.isdir(os.path.join(lands_dir, d)))
    changes = build_changes(commits, files_of, lambda n: fetch_body(args.repo, n))
    sys.stdout.write(render(changes, args.repo, args.markdown, args.max or None))
    return 0


if __name__ == "__main__":
    sys.exit(main())
