#!/usr/bin/env python3
"""Release notes for testers, from the pull requests merged between two builds.

    release_notes.py PREVIOUS HEAD [--repo owner/name] [--markdown] [--max N]

Lists the pull requests merged on main between PREVIOUS (the last build's
commit or tag) and HEAD, and collects the lines each one wrote for testers in
its "For testers" section:

    ## For testers

    - What changed: Waterfalls now look like falling water.
    - What to test: Fly to Cliff falls and watch the water from close up.

Only those lines go into the notes, word for word, so the notes read as
plainly as the people who wrote them. A pull request without them, or with
"Nothing", is left out; if any were left out, one closing line says the build
also has smaller fixes. Titles and changed files are never used, because they
are written for coders.

Plain text (the default) is for TestFlight's What to Test, which takes at
most 4,000 characters; --markdown is for the GitHub release body. Pull
request bodies come from the GitHub API through gh when GH_TOKEN is set.
Never fails the build: on any git or API error it writes what it has.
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
# Short enough to read on a phone in TestFlight.
MAX_NEW = 8
MAX_TEST = 6

NOTHING_NEW = "Small fixes and improvements you won't notice."
PLAY_AS_USUAL = "Play as usual and tell us about anything that breaks."
ALSO_FIXES = "Also smaller fixes and improvements."


@dataclass
class Change:
    number: int | None
    changed: list[str] = field(default_factory=list)
    to_test: list[str] = field(default_factory=list)
    skip: bool = False


def pr_number(subject: str) -> int | None:
    """The pull request is the last (#N) on a squash merge's subject."""
    found = re.findall(r"\(#(\d+)\)", subject)
    return int(found[-1]) if found else None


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


def git(*args: str) -> str:
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout


def list_commits(previous: str, head: str) -> list[tuple[str, str]]:
    out = git("log", "--first-parent", "--reverse", "--format=%H%x00%s", f"{previous}..{head}")
    return [tuple(line.split("\x00", 1)) for line in out.splitlines() if "\x00" in line]


def fetch_body(repo: str, number: int) -> str | None:
    if not os.environ.get("GH_TOKEN") or not repo:
        return None
    try:
        out = subprocess.run(["gh", "api", f"repos/{repo}/pulls/{number}"],
                             check=True, capture_output=True, text=True, timeout=30).stdout
        return json.loads(out).get("body")
    except (subprocess.SubprocessError, OSError, ValueError):
        return None


def build_changes(commits, body_of) -> list[Change]:
    changes = []
    for _sha, subject in commits:
        number = pr_number(subject)
        change = Change(number=number)
        if number:
            change.changed, change.to_test, change.skip = parse_testers_section(body_of(number))
        changes.append(change)
    return changes


def capitalise(text: str) -> str:
    """Upper-cases the first letter, but leaves names like iMessage alone."""
    if len(text) > 1 and text[0].islower() and text[1].isupper():
        return text
    return text[:1].upper() + text[1:]


def end_sentence(text: str) -> str:
    text = capitalise(text.strip())
    return text if text[-1:] in ".!?" else text + "."


def render(changes: list[Change], markdown: bool = False, limit: int | None = TESTFLIGHT_LIMIT) -> str:
    new: list[str] = []
    test: list[str] = []
    unlisted = 0
    for c in changes:
        if c.skip:
            continue
        if not c.changed:
            unlisted += 1
            continue
        new += [end_sentence(t) for t in c.changed]
        test += [end_sentence(t) for t in c.to_test if end_sentence(t) not in test]

    # Newest changes matter most to someone opening the build.
    new = list(reversed(new))
    test = list(reversed(test))
    extra_fixes = unlisted > 0 or len(new) > MAX_NEW
    new, test = new[:MAX_NEW], test[:MAX_TEST]
    if not new:
        new = [NOTHING_NEW]
        extra_fixes = False
    if not test:
        test = [PLAY_AS_USUAL]

    head_new, head_test = ("## What's new", "## What to test") if markdown else ("What's new", "What to test")

    def assemble(new_lines: list[str], test_lines: list[str]) -> str:
        tail = ["", ALSO_FIXES] if extra_fixes else []
        return "\n".join([head_new, "", *[f"- {t}" for t in new_lines], *tail,
                          "", head_test, "", *[f"- {t}" for t in test_lines]]) + "\n"

    text = assemble(new, test)
    while limit and len(text) > limit and (len(new) > 1 or len(test) > 1):
        if len(new) >= len(test) and len(new) > 1:
            new.pop()
            extra_fixes = True
        else:
            test.pop()
        text = assemble(new, test)
    if limit and len(text) > limit:
        text = text[: limit - 2].rstrip() + "\n"
    return text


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
    changes = build_changes(commits, lambda n: fetch_body(args.repo, n))
    sys.stdout.write(render(changes, args.markdown, args.max or None))
    return 0


if __name__ == "__main__":
    sys.exit(main())
