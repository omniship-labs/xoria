#!/usr/bin/env python3
"""Checks the sandboxed Mac app that a Godot "macOS App Store" preset exports,
before testflight.yml signs it for the Mac App Store, and writes the
entitlements Godot gave it so the App Store signature keeps them.

    python3 tools/ci/check_mac_app.py <folder with the .app> [--bundle-id ID] [--game-center] [--entitlements out.plist]

Plain Python with no Mac tools, so it runs (and is tested) on Linux too.
Exits 1 with one line per problem when the app would be refused:

- Info.plist names the bundle ID (dev.omniship.xoria unless --bundle-id
  says another; nothing else here is specific to Xoria), a whole-number build
  number, a games category and the line macOS shows when it asks for Bluetooth.
- The program is a universal binary (Apple silicon and Intel).
- The icon has the 1024 px size the App Store asks for.
- The ad-hoc signature carries the App Sandbox, network client (online play)
  and Bluetooth (friends close by), and nothing a store build must not have: debugging, or network
  server. This build takes no incoming connections, and App Review turned
  down 1.0.0 for asking to (28 Dec 2026).
- With --game-center, the Game Center add-on's Mac library (GameCenterKit,
  fetched by tools/ci/fetch_game_center.sh) is in Contents/Frameworks; when
  it is there, with or without the flag, it is universal.

The entitlements written out leave out library validation: Godot adds that
exception to its ad-hoc signature so the unsigned library loads, but the App
Store signature signs the library with the same team as the app, so it isn't
needed there. macos_app_store.sh adds the app and team identifiers, and
Game Center when the library is in the app.
"""

import plistlib
import re
import struct
import sys
from pathlib import Path

BUNDLE_ID = "dev.omniship.xoria"
REQUIRED_ENTITLEMENTS = (
    "com.apple.security.app-sandbox",
    "com.apple.security.network.client",
    "com.apple.security.device.bluetooth",
)
FORBIDDEN_ENTITLEMENTS = (
    "com.apple.security.get-task-allow",
    "com.apple.security.network.server",
)
# Only for Godot's ad-hoc signature (see the top of this file).
AD_HOC_ONLY_ENTITLEMENTS = ("com.apple.security.cs.disable-library-validation",)
# The release library of the Game Center add-on, as Godot copies it.
GAME_CENTER_LIBRARY = "libgamecenter.macos.template_release.universal.dylib"

FAT_MAGIC = 0xCAFEBABE
CPU_ARM64 = 0x0100000C
CPU_X86_64 = 0x01000007


def find_app(folder: Path) -> Path:
    apps = sorted(folder.glob("*.app"))
    if len(apps) != 1:
        raise SystemExit(f"Expected one .app in {folder}, found {len(apps)}")
    return apps[0]


def fat_cpus(data: bytes) -> set:
    """The CPU types of a universal (fat) Mach-O, or an empty set."""
    if len(data) < 8 or struct.unpack(">I", data[:4])[0] != FAT_MAGIC:
        return set()
    count = struct.unpack(">I", data[4:8])[0]
    return {struct.unpack(">i", data[8 + 20 * i:12 + 20 * i])[0] for i in range(count)}


def icns_types(data: bytes) -> list:
    types, i = [], 8
    while i + 8 <= len(data):
        kind = data[i:i + 4].decode("latin-1")
        size = struct.unpack(">I", data[i + 4:i + 8])[0]
        if size < 8:
            break
        types.append(kind)
        i += size
    return types


ENTITLEMENTS_MAGIC = b"\xfa\xde\x71\x71"  # CSMAGIC_EMBEDDED_ENTITLEMENTS


def embedded_entitlements(data: bytes):
    """The entitlements plist in the program's code signature, or None.

    Each slice of a universal binary has its own signature; this reads the
    first entitlements blob (magic, big-endian length, plist), which is the
    same in every slice Godot signs.
    """
    at = data.find(ENTITLEMENTS_MAGIC)
    while at != -1:
        size = struct.unpack(">I", data[at + 4:at + 8])[0]
        blob = data[at + 8:at + size]
        try:
            return plistlib.loads(blob)
        except Exception:  # noqa: BLE001 - the magic bytes by chance, keep looking
            at = data.find(ENTITLEMENTS_MAGIC, at + 4)
    return None


def check(folder: Path, bundle_id: str = BUNDLE_ID, game_center: bool = False):
    """Returns (problems, entitlements)."""
    app = find_app(folder)
    problems = []
    info_path = app / "Contents" / "Info.plist"
    if not info_path.is_file():
        return [f"{app.name} has no Info.plist"], None
    info = plistlib.loads(info_path.read_bytes())

    if info.get("CFBundleIdentifier") != bundle_id:
        problems.append(f"Bundle ID is {info.get('CFBundleIdentifier')!r}, not {bundle_id}")
    if not re.fullmatch(r"\d{6,}(\.\d+)?", str(info.get("CFBundleVersion", ""))):
        problems.append(f"Build number {info.get('CFBundleVersion')!r} is not a merge count (stamped by build-xoria.yml)")
    if not str(info.get("LSApplicationCategoryType", "")).startswith("public.app-category."):
        problems.append("No app category (LSApplicationCategoryType)")
    if not info.get("NSBluetoothAlwaysUsageDescription"):
        problems.append("No Bluetooth line (NSBluetoothAlwaysUsageDescription) for nearby play")

    exe = app / "Contents" / "MacOS" / str(info.get("CFBundleExecutable", ""))
    if not exe.is_file():
        problems.append(f"No program at Contents/MacOS/{info.get('CFBundleExecutable')}")
        return problems, None
    data = exe.read_bytes()
    cpus = fat_cpus(data)
    if not {CPU_ARM64, CPU_X86_64} <= cpus:
        problems.append("The program is not a universal binary (Apple silicon and Intel)")

    icon = app / "Contents" / "Resources" / str(info.get("CFBundleIconFile", "icon.icns"))
    if not icon.is_file():
        problems.append(f"No icon at Contents/Resources/{icon.name}")
    elif "ic10" not in icns_types(icon.read_bytes()):
        problems.append("The icon has no 1024 px size (ic10)")

    entitlements = embedded_entitlements(data)
    if entitlements is None:
        problems.append("The program's signature carries no entitlements (is codesign on in the preset?)")
    else:
        for key in REQUIRED_ENTITLEMENTS:
            if entitlements.get(key) is not True:
                problems.append(f"Missing entitlement {key}")
        for key in FORBIDDEN_ENTITLEMENTS:
            if key in entitlements:
                problems.append(f"Entitlement {key} must not be in a store build")
        entitlements = {k: v for k, v in entitlements.items() if k not in AD_HOC_ONLY_ENTITLEMENTS}

    library = app / "Contents" / "Frameworks" / GAME_CENTER_LIBRARY
    if not library.is_file():
        if game_center:
            problems.append(f"No Game Center library at Contents/Frameworks/{GAME_CENTER_LIBRARY} "
                            "(tools/ci/fetch_game_center.sh runs before this export)")
    elif not {CPU_ARM64, CPU_X86_64} <= fat_cpus(library.read_bytes()):
        problems.append("The Game Center library is not universal (Apple silicon and Intel)")
    return problems, entitlements


def main(argv: list) -> int:
    if not argv or argv[0].startswith("-"):
        print(__doc__.strip().splitlines()[2].strip())
        return 2
    folder = Path(argv[0])
    out = None
    if "--entitlements" in argv:
        out = Path(argv[argv.index("--entitlements") + 1])
    bundle_id = BUNDLE_ID
    if "--bundle-id" in argv:
        bundle_id = argv[argv.index("--bundle-id") + 1]
    problems, entitlements = check(folder, bundle_id, "--game-center" in argv)
    for p in problems:
        print(f"::error::{p}")
    if problems:
        return 1
    if out is not None:
        out.write_bytes(plistlib.dumps(entitlements))
    print(f"{find_app(folder).name}: ready for Mac App Store signing ({', '.join(sorted(entitlements))})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
