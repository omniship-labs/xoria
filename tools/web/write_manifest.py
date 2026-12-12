#!/usr/bin/env python3
"""Write the org homepage manifest into the GitHub Pages site folder.

Usage: python3 tools/web/write_manifest.py <site-dir>

project.config.json is the editable source of Xoria's facts (same contract as
murmur, envdock and eyeread). This writes <site-dir>/omniship-project.json and
copies the brand mark (site/mark.svg) to <site-dir>/mark.svg, which the manifest points at.
"""
import json
import os
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("usage: write_manifest.py <site-dir>")
    site = Path(sys.argv[1])
    site.mkdir(parents=True, exist_ok=True)

    config = json.loads((ROOT / "project.config.json").read_text())
    href = config["href"].rstrip("/")
    # The repo slug comes from the CI environment, so it can't drift from the
    # real repository name.
    repo = os.environ.get("GITHUB_REPOSITORY", "omniship-labs/xoria").split("/")[-1]

    manifest = {
        "repo": repo,
        "name": config["name"],
        "category": config["category"],
        "description": config["description"],
        "language": config["language"],
        "accent": config["accent"],
        "href": config["href"],
        "mark": f"{href}/mark.svg",
    }
    (site / "omniship-project.json").write_text(json.dumps(manifest, indent=2) + "\n")
    mark = ROOT / "site" / "mark.svg"
    if (site / "mark.svg").resolve() != mark.resolve():
        shutil.copyfile(mark, site / "mark.svg")
    print(f"Wrote {site / 'omniship-project.json'}")


if __name__ == "__main__":
    main()
