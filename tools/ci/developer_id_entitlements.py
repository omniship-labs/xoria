#!/usr/bin/env python3
"""Writes the entitlements a Mac app keeps when it is signed with a Developer
ID certificate for download from the web (.github/actions/mac-notarize,
tools/ci/macos_developer_id.sh).

    python3 tools/ci/developer_id_entitlements.py <app or folder with one .app> <out.plist>

Reads the entitlements from the app's current (ad-hoc) signature, the ones
the export gave it, and drops the ones Apple's notary service refuses or that
only mean something inside the App Store sandbox. Plain Python with no Mac
tools, so it runs (and is tested) on Linux too, and it names no app, so any
project's Mac app can use it.
"""

import plistlib
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from check_mac_app import embedded_entitlements  # noqa: E402

# Notarization refuses a debugger entitlement; the store's identifiers and
# the sandbox belong to App Store builds, not Developer ID ones.
DROPPED_PREFIXES = (
    "com.apple.security.get-task-allow",
    "com.apple.application-identifier",
    "com.apple.developer.team-identifier",
    "com.apple.security.app-sandbox",
)


def find_app(path: Path) -> Path:
    if path.suffix == ".app":
        return path
    apps = sorted(path.glob("*.app"))
    if len(apps) != 1:
        raise SystemExit(f"Expected one .app in {path}, found {len(apps)}")
    return apps[0]


def developer_id_entitlements(app: Path) -> dict:
    info = plistlib.loads((app / "Contents" / "Info.plist").read_bytes())
    exe = app / "Contents" / "MacOS" / str(info.get("CFBundleExecutable", ""))
    if not exe.is_file():
        raise SystemExit(f"No program at Contents/MacOS/{info.get('CFBundleExecutable')}")
    current = embedded_entitlements(exe.read_bytes()) or {}
    return {k: v for k, v in current.items() if not k.startswith(DROPPED_PREFIXES)}


def main(argv: list) -> int:
    if len(argv) != 2:
        print(__doc__.strip().splitlines()[4].strip())
        return 2
    app = find_app(Path(argv[0]))
    kept = developer_id_entitlements(app)
    Path(argv[1]).write_bytes(plistlib.dumps(kept))
    print(f"{app.name}: Developer ID entitlements: {', '.join(sorted(kept)) or 'none'}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
