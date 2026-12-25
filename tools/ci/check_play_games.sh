#!/usr/bin/env bash
# Checks that a Google Play bundle really carries Google Play Games: the
# plugin's code, the game's id, and the manifest line that names it. Without
# any one of them the game runs but never signs in, which nothing else in CI
# would notice. Also refuses the advertising ID permission, which Google
# libraries sometimes bring along: Xoria tells Google Play it doesn't use one.
#
# Usage: check_play_games.sh <bundle.aab> <game id>
set -euo pipefail

aab="$1"
game_id="$2"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
unzip -q -o "$aab" 'base/manifest/*' 'base/dex/*' 'base/resources.pb' -d "$work"

need() { # text, file or folder, what is missing
  grep -r -a -q -F "$1" "$work/$2" || { echo "::error::The Google Play bundle has no $3 (addons/xoria_native/play_games_export.gd)"; exit 1; }
}
need "godotplaygameservices/GodotAndroidPlugin" base/dex "Google Play Games plugin"
need "org.godotengine.plugin.v2.GodotPlayGameServices" base/manifest "Google Play Games plugin in its manifest"
need "com.google.android.gms.games.APP_ID" base/manifest "Google Play Games id in its manifest"
need "$game_id" base/resources.pb "game id $game_id"
if grep -a -q -F "com.google.android.gms.permission.AD_ID" "$work/base/manifest/AndroidManifest.xml"; then
  echo "::error::A library added the advertising ID permission, which Xoria tells Google Play it doesn't use"
  exit 1
fi
echo "The bundle carries Google Play Games for game $game_id."
