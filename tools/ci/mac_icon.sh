#!/usr/bin/env bash
# Gives an exported Mac app the layered Liquid Glass icon (issue #561). Runs on
# a Mac with Xcode 26 or later. Godot exports on Linux, where Apple's icon
# compiler doesn't run, so the signing steps add it before they sign.
#
#   mac_icon.sh add <App.app>
#       Puts the compiled icon in the app and names it in its Info.plist.
#   mac_icon.sh compile <folder>
#       Only compiles it into <folder>, to check it.
#
# macOS 26 and later draw the layered icon. Older ones don't know the key and
# keep the flat .icns Godot put in the app, which stays as it is.
set -euo pipefail

ICON="$(cd "$(dirname "$0")/../.." && pwd)/addons/xoria_native/ios/Icon/AppIcon.icon"
NAME="$(basename "$ICON" .icon)"

compile() {
  mkdir -p "$1"
  # Full paths: actool resolves others from a folder of its own.
  local out
  out="$(cd "$1" && pwd)"
  xcrun actool "$ICON" --compile "$out" --app-icon "$NAME" --platform macosx \
    --minimum-deployment-target 11.0 --output-partial-info-plist "$out/partial.plist" \
    --errors --warnings --output-format human-readable-text
  # actool can report a problem and still succeed.
  [ -f "$out/Assets.car" ] || { echo "::error::actool made no Assets.car from $ICON"; exit 1; }
}

case "${1:-}" in
  compile)
    compile "${2:?folder missing}"
    ls -la "$2"
    ;;
  add)
    app="${2:?app missing}"
    plist="$app/Contents/Info.plist"
    [ -f "$plist" ] || { echo "::error::$app is not a Mac app"; exit 1; }
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT
    compile "$work"
    cp "$work/Assets.car" "$app/Contents/Resources/Assets.car"
    /usr/libexec/PlistBuddy -c "Delete :CFBundleIconName" "$plist" 2>/dev/null || true
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconName string $NAME" "$plist"
    echo "Added the layered icon to $app"
    ;;
  *)
    echo "usage: $0 add <App.app> | compile <folder>" >&2
    exit 2
    ;;
esac
