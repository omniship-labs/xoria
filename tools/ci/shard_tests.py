#!/usr/bin/env python3
"""Print the GUT test scripts for one CI shard, as a comma-separated list.

    shard_tests.py INDEX COUNT      (INDEX counts from 0)

Scripts are dealt out largest first to the shard with the least work so far,
using the measured seconds in tools/ci/test_weights.txt (unlisted scripts
count as 5 s). Every script lands in exactly one shard.

With XORIA_SKIP_LADDER=true the slow AI ladder test is left out.
"""
import os
import pathlib
import sys

SLOW_LADDER = "tests/ai/test_ladder.gd"

DEFAULT_SECONDS = 5
root = pathlib.Path(__file__).resolve().parents[2]


def main() -> None:
    index, count = int(sys.argv[1]), int(sys.argv[2])
    weights = {}
    for line in (root / "tools/ci/test_weights.txt").read_text().splitlines():
        if line.strip() and not line.startswith("#"):
            seconds, path = line.split()
            weights[path] = int(seconds)
    scripts = sorted(p.relative_to(root).as_posix() for p in (root / "tests").rglob("test_*.gd"))
    if os.environ.get("XORIA_SKIP_LADDER") == "true":
        scripts.remove(SLOW_LADDER)
    scripts.sort(key=lambda s: (-weights.get(s, DEFAULT_SECONDS), s))
    load = [0] * count
    shards = [[] for _ in range(count)]
    for s in scripts:
        i = load.index(min(load))
        shards[i].append(s)
        load[i] += weights.get(s, DEFAULT_SECONDS)
    print(",".join("res://" + s for s in sorted(shards[index])))


main()
