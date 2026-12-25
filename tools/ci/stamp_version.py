#!/usr/bin/env python3
"""Stamp a version into project.godot (application/config/version).

Usage: python3 tools/ci/stamp_version.py <version> [path/to/project.godot]
       python3 tools/ci/stamp_version.py --build <number> <x.y.z> [path/to/project.godot]
       python3 tools/ci/stamp_version.py --commit <short sha> [path/to/project.godot]

The committed project.godot carries no version: tags are the only record of
what shipped, and CI stamps the resolved version on every build without
committing it back. The game reads it with
ProjectSettings.get_setting("application/config/version").

With --build it stamps the phone build number and the plain X.Y.Z store
version as application/config/build and application/config/short_version,
which About shows as "0.2.0 (20261224.1821)". With --commit it stamps the commit as
application/config/commit, which About shows after it.
"""
import re
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[2] / "project.godot"


def stamp(text: str, key: str, value: str) -> str:
    """Sets application/config/<key> to value in project.godot's text."""
    line = f'config/{key}="{value}"'
    if re.search(rf"^config/{re.escape(key)}=.*$", text, flags=re.M):
        return re.sub(rf"^config/{re.escape(key)}=.*$", line, text, flags=re.M)
    text, count = re.subn(r"^\[application\]\n\n?", f"[application]\n\n{line}\n", text, count=1, flags=re.M)
    if count != 1:
        sys.exit("project.godot has no [application] section")
    return text


def main() -> None:
    args = sys.argv[1:]
    if args[:1] == ["--build"]:
        # --build <number> <x.y.z> [project.godot]: the phone build number and
        # store version, which About shows as "0.2.0 (20261224.1821)".
        if len(args) not in (3, 4) or not re.fullmatch(r"\d+(\.\d+)?", args[1]) or not re.fullmatch(r"\d+\.\d+\.\d+", args[2]):
            sys.exit("usage: stamp_version.py --build <number> <x.y.z> [path/to/project.godot]")
        project = Path(args[3]) if len(args) == 4 else PROJECT
        text = stamp(project.read_text(), "build", args[1])
        project.write_text(stamp(text, "short_version", args[2]))
        print(f"Stamped build {args[2]} ({args[1]})")
        return
    if args[:1] == ["--commit"]:
        if len(args) not in (2, 3) or not re.fullmatch(r"[0-9a-f]{7,40}", args[1]):
            sys.exit("usage: stamp_version.py --commit <short sha> [path/to/project.godot]")
        project = Path(args[2]) if len(args) == 3 else PROJECT
        project.write_text(stamp(project.read_text(), "commit", args[1]))
        print(f"Stamped commit {args[1]}")
        return
    if len(args) not in (1, 2) or not args[0]:
        sys.exit("usage: stamp_version.py <version> [path/to/project.godot]\n"
                 "       stamp_version.py --build <number> <x.y.z> [path/to/project.godot]")
    version = args[0]
    project = Path(args[1]) if len(args) == 2 else PROJECT
    project.write_text(stamp(project.read_text(), "version", version))
    print(f"Stamped version {version}")


if __name__ == "__main__":
    main()
