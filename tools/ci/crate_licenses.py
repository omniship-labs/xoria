#!/usr/bin/env python3
"""Prints the licence of every library built into a Rust program, to ship
beside it.

    python3 tools/ci/crate_licenses.py native/bluetooth/Cargo.toml x86_64-pc-windows-gnu

A library offered under several licences goes in under MIT when that is one of
them. Fails when a library ships no licence text and names no licence.
"""

import json
import subprocess
import sys
from pathlib import Path


def text_of(folder):
    files = [f for f in sorted(folder.iterdir())
             if f.is_file() and f.name.lower().startswith(("license", "licence", "copying"))]
    mit = [f for f in files if "mit" in f.name.lower()]
    return "\n".join(f.read_text(encoding="utf-8", errors="replace").strip() for f in (mit or files))


def shipped(graph):
    """The packages that end up in the program: not the build-time ones."""
    nodes = {n["id"]: n for n in graph["resolve"]["nodes"]}
    kinds = {p["id"]: [k for t in p["targets"] for k in t["kind"]] for p in graph["packages"]}
    seen, left = set(), [graph["resolve"]["root"]]
    while left:
        each = left.pop()
        if each in seen or "proc-macro" in kinds[each]:
            continue
        seen.add(each)
        left += [d["pkg"] for d in nodes[each]["deps"] if any(k["kind"] is None for k in d["dep_kinds"])]
    return seen - {graph["resolve"]["root"]}


def main(manifest, triple):
    graph = json.loads(subprocess.run(
        ["cargo", "metadata", "--locked", "--format-version", "1", "--manifest-path", manifest,
         "--filter-platform", triple], check=True, stdout=subprocess.PIPE).stdout)
    ids = shipped(graph)
    print("xoria-bluetooth is part of Xoria. It has these libraries in it, each under its own licence.")
    for p in sorted((p for p in graph["packages"] if p["id"] in ids), key=lambda p: p["name"]):
        text = text_of(Path(p["manifest_path"]).parent)
        if not text and not p["license"]:
            sys.exit(f"{p['name']} {p['version']} has no licence")
        print(f"\n{'=' * 72}\n{p['name']} {p['version']} ({p['license']})\n{p['repository'] or ''}\n\n{text}")


if __name__ == "__main__":
    main(*sys.argv[1:])
