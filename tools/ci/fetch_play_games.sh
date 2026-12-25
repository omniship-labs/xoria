#!/usr/bin/env bash
# Puts the Android library of the Google Play Games Services plugin (MIT,
# https://github.com/godot-sdk-integrations/godot-play-game-services) into the
# project before the Google Play bundle's export, where
# addons/xoria_native/play_games_export.gd picks it up. Only the library and
# its licence are taken: the plugin's own scripts aren't used.
# The release is pinned by tag and SHA-256, so a changed or swapped download
# fails the build instead of shipping. Run from the project folder; remove
# addons/play_games after the export so no other build carries it.
#
# For tests, ARCHIVE=<path to a zip> skips the download and EXPECTED_SHA256 can
# be set to match it.
set -euo pipefail

TAG="${TAG:-v3.4.0}"
EXPECTED_SHA256="${EXPECTED_SHA256:-3a1af78f5b9cbf13253b6bffb7795f0c1a9e7d1495052cd456bb6cfb1c265edd}"
REPO="godot-sdk-integrations/godot-play-game-services"
ASSET="addons.zip"
FROM="addons/GodotPlayGameServices"
LIBRARY="GodotPlayGameServices-release.aar"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

archive="${ARCHIVE:-}"
if [ -z "$archive" ]; then
  gh release download "$TAG" --repo "$REPO" --pattern "$ASSET" --dir "$work"
  archive="$work/$ASSET"
fi

actual=$(sha256sum "$archive" | cut -d' ' -f1)
if [ "$actual" != "$EXPECTED_SHA256" ]; then
  echo "::error::Google Play Games Services plugin $TAG has SHA-256 $actual, expected $EXPECTED_SHA256"
  exit 1
fi

unzip -q -o "$archive" -d "$work/plugin"
test -f "$work/plugin/$FROM/bin/release/$LIBRARY" || { echo "::error::The plugin has no $LIBRARY"; exit 1; }
mkdir -p addons/play_games
cp "$work/plugin/$FROM/bin/release/$LIBRARY" "$work/plugin/$FROM/LICENSE" addons/play_games/
echo "Google Play Games Services plugin $TAG installed."
