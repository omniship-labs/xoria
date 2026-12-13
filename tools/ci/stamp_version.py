#!/usr/bin/env python3
"""Stamp a version into project.godot (application/config/version).

Usage: python3 tools/ci/stamp_version.py <version> [path/to/project.godot]

The committed project.godot carries no version: tags are the only record of
what shipped, and CI stamps the resolved version on every build without
committing it back. The game reads it with
ProjectSettings.get_setting("application/config/version").
"""
import re
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[2] / "project.godot"


def main() -> None:
    if len(sys.argv) not in (2, 3) or not sys.argv[1]:
        sys.exit("usage: stamp_version.py <version> [path/to/project.godot]")
    version = sys.argv[1]
    project = Path(sys.argv[2]) if len(sys.argv) == 3 else PROJECT
    text = project.read_text()
    line = f'config/version="{version}"'
    if re.search(r"^config/version=.*$", text, flags=re.M):
        text = re.sub(r"^config/version=.*$", line, text, flags=re.M)
    else:
        text, count = re.subn(r"^\[application\]\n\n?", f"[application]\n\n{line}\n", text, count=1, flags=re.M)
        if count != 1:
            sys.exit("project.godot has no [application] section")
    project.write_text(text)
    print(f"Stamped version {version}")


if __name__ == "__main__":
    main()
