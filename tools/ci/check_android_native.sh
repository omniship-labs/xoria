#!/usr/bin/env bash
# Checks that an Android build really carries Xoria's own native code
# (addons/xoria_native/android): the class, the manifest line that makes Godot
# start it, and the filter that opens invite links in the app. Without any one
# of them the game runs, but links open the browser and there is no share
# sheet, which nothing else in CI would notice.
#
# Usage: check_android_native.sh <Xoria.apk or Xoria.aab>
set -euo pipefail

app="$1"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
unzip -q -o "$app" '*AndroidManifest.xml' '*.dex' -d "$work"
# An APK's manifest is packed with its text in UTF-16 or UTF-8, a bundle's in
# UTF-8: taking out the zero bytes leaves plain text either way.
find "$work" -name AndroidManifest.xml -exec cat {} + | tr -d '\000' > "$work/manifest.txt"
find "$work" -name '*.dex' -exec cat {} + > "$work/code.txt"

need() { # text, file, what is missing
  grep -a -q -F "$1" "$work/$2" || { echo "::error::$(basename "$app") has no $3 (addons/xoria_native/android_export.gd)"; exit 1; }
}
need "Ldev/omniship/xoria/XoriaNative;" code.txt "native Android code"
need "org.godotengine.plugin.v2.XoriaNative" manifest.txt "native Android code in its manifest"
need "xoria.omniship.dev" manifest.txt "invite links in its manifest"
need "Ldev/omniship/xoria/XoriaBle;" code.txt "Bluetooth code"
need "android.permission.BLUETOOTH_SCAN" manifest.txt "Bluetooth in its manifest"
# Scanning without neverForLocation, or for an older Android, means asking
# where the player is.
for never in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION; do
  if grep -a -q -F "android.permission.$never" "$work/manifest.txt"; then
    echo "::error::$(basename "$app") asks for the player's location ($never)"
    exit 1
  fi
done
echo "$(basename "$app") carries Xoria's native code."
