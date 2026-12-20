#!/usr/bin/env bash
# Signs the sandboxed Mac app from the "macOS App Store" preset for the Mac
# App Store and wraps it in a signed installer package (testflight.yml, job
# mac). Runs on a Mac.
#
#   macos_app_store.sh check <folder>
#       Checks the unsigned app (tools/ci/check_mac_app.py).
#   macos_app_store.sh sign <folder> <profile> <team id> <keychain> <out.pkg>
#       Renames the bundle Xoria.app, embeds the provisioning profile, signs
#       the app with the Apple Distribution identity in <keychain> (keeping the
#       entitlements Godot gave it, plus Game Center and the app and team
#       identifiers a TestFlight build needs) and builds <out.pkg> signed with
#       the Mac Installer Distribution identity.
#
# The profile must be a Mac App Store Connect profile for dev.omniship.xoria
# from the same team, with Game Center; the script stops if it isn't.
set -euo pipefail

BUNDLE_ID="dev.omniship.xoria"
HERE="$(cd "$(dirname "$0")" && pwd)"

die() { echo "::error::$*" >&2; exit 1; }

cmd="${1:-}"
case "$cmd" in
  check)
    [ $# -eq 2 ] || die "usage: $0 check <folder>"
    python3 "$HERE/check_mac_app.py" "$2"
    ;;

  sign)
    [ $# -eq 6 ] || die "usage: $0 sign <folder> <profile> <team id> <keychain> <out.pkg>"
    folder="$2"; profile="$3"; team="$4"; keychain="$5"; out="$6"
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT

    python3 "$HERE/check_mac_app.py" "$folder" --entitlements "$work/entitlements.plist"
    app="$(find "$folder" -maxdepth 1 -name '*.app' | head -n 1)"

    # Godot names the bundle after the project's full title; the store and
    # the Applications folder show the app as Xoria.
    if [ "$app" != "$folder/Xoria.app" ]; then
      mv "$app" "$folder/Xoria.app"
      app="$folder/Xoria.app"
    fi
    plist="$app/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleName Xoria" "$plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName Xoria" "$plist"

    # The profile must be for this app and team, or App Store Connect
    # refuses the build after the upload.
    security cms -D -i "$profile" > "$work/profile.plist"
    profile_app_id="$(/usr/libexec/PlistBuddy -c "Print :Entitlements:com.apple.application-identifier" "$work/profile.plist")"
    [ "$profile_app_id" = "$team.$BUNDLE_ID" ] \
      || die "The provisioning profile is for $profile_app_id, not $team.$BUNDLE_ID"
    if /usr/libexec/PlistBuddy -c "Print :ProvisionedDevices" "$work/profile.plist" > /dev/null 2>&1; then
      die "The provisioning profile lists devices: it is a development profile, not Mac App Store Connect"
    fi
    # Game Center (the GameCenterKit library in Contents/Frameworks) only
    # signs in when the profile allows it.
    gc="$(/usr/libexec/PlistBuddy -c "Print :Entitlements:com.apple.developer.game-center" "$work/profile.plist" 2>/dev/null || true)"
    [ "$gc" = "true" ] \
      || die "The provisioning profile has no Game Center: turn it on for the App ID $BUNDLE_ID and download the profile again"
    cp "$profile" "$app/Contents/embedded.provisionprofile"

    # TestFlight needs the app and team identifiers in the signature too, and
    # Game Center its own entitlement.
    ent="$work/entitlements.plist"
    /usr/libexec/PlistBuddy -c "Add :com.apple.developer.game-center bool true" "$ent"
    /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $team.$BUNDLE_ID" "$ent"
    /usr/libexec/PlistBuddy -c "Add :com.apple.developer.team-identifier string $team" "$ent"

    app_identity="$(security find-identity -v -p codesigning "$keychain" \
      | grep -E '"(Apple Distribution|3rd Party Mac Developer Application): .*\('"$team"'\)"' \
      | head -n 1 | awk '{print $2}')"
    installer_identity="$(security find-identity -v "$keychain" \
      | grep -E '"(3rd Party Mac Developer Installer|Mac Installer Distribution): .*\('"$team"'\)"' \
      | head -n 1 | awk '{print $2}')"
    [ -n "$app_identity" ] || die "No Apple Distribution certificate for team $team in the keychain"
    [ -n "$installer_identity" ] || die "No Mac Installer Distribution certificate for team $team in the keychain"

    # Nested code first (libraries get no entitlements), then the app.
    if [ -d "$app/Contents/Frameworks" ]; then
      find "$app/Contents/Frameworks" -depth \( -name '*.dylib' -o -name '*.framework' \) -print0 \
        | while IFS= read -r -d '' nested; do
            codesign --force --sign "$app_identity" --keychain "$keychain" "$nested"
          done
    fi
    codesign --force --sign "$app_identity" --keychain "$keychain" --entitlements "$ent" "$app"
    codesign --verify --strict --deep --verbose=2 "$app"
    echo "Signed with these entitlements:"
    codesign -d --entitlements - --xml "$app" 2>/dev/null | plutil -convert xml1 -o - - || true

    productbuild --component "$app" /Applications --sign "$installer_identity" --keychain "$keychain" "$out"
    pkgutil --check-signature "$out"
    ;;

  *)
    die "usage: $0 check <folder> | sign <folder> <profile> <team id> <keychain> <out.pkg>"
    ;;
esac
