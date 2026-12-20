#!/usr/bin/env bash
# Puts the GameCenterKit add-on (MIT, https://github.com/keremvatandas/godot-ios-gamecenter)
# into the project before the iPhone and Mac App Store exports, and turns its
# editor plug-in on. The iPhone export links its iOS library; the Mac export
# copies its universal Mac library into the app's Contents/Frameworks.
# The release is pinned by tag and SHA-256, so a changed or swapped download
# fails the build instead of shipping. Run from the project folder.
#
# For tests, ARCHIVE=<path to a zip> skips the download and EXPECTED_SHA256 can
# be set to match it.
set -euo pipefail

TAG="${TAG:-v1.0.1}"
EXPECTED_SHA256="${EXPECTED_SHA256:-b27db4e3192d6fa07ec33b6af8d109d6ee4dab5a0b4b0895d23dd5f26e50b92f}"
REPO="keremvatandas/godot-ios-gamecenter"
ASSET="gamecenter-addon.zip"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

archive="${ARCHIVE:-}"
if [ -z "$archive" ]; then
  gh release download "$TAG" --repo "$REPO" --pattern "$ASSET" --dir "$work"
  archive="$work/$ASSET"
fi

actual=$(sha256sum "$archive" | cut -d' ' -f1)
if [ "$actual" != "$EXPECTED_SHA256" ]; then
  echo "::error::GameCenterKit $TAG has SHA-256 $actual, expected $EXPECTED_SHA256"
  exit 1
fi

unzip -q -o "$archive" -d .
test -f addons/gamecenter/plugin.cfg || { echo "::error::The add-on has no addons/gamecenter/plugin.cfg"; exit 1; }
test -d addons/gamecenter/bin/libgamecenter.ios.xcframework || { echo "::error::The add-on has no iOS library"; exit 1; }
test -f addons/gamecenter/bin/libgamecenter.macos.template_release.universal.dylib || { echo "::error::The add-on has no Mac library"; exit 1; }

python3 - <<'PY'
import re
p = "project.godot"
s = open(p, encoding="utf-8").read()
plugin = "res://addons/gamecenter/plugin.cfg"
if plugin in s:
    raise SystemExit(0)
m = re.search(r'enabled=PackedStringArray\(([^)]*)\)', s)
if not m:
    raise SystemExit("project.godot has no enabled plug-in list")
inner = m.group(1).strip()
new = f'enabled=PackedStringArray({inner + ", " if inner else ""}"{plugin}")'
open(p, "w", encoding="utf-8").write(s[:m.start()] + new + s[m.end():])
PY
echo "GameCenterKit $TAG installed and enabled."
