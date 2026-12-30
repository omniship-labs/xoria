#!/usr/bin/env bash
# Signs a sandboxed Mac app (exported by a Godot "macOS App Store" preset)
# for the Mac App Store and wraps it in a signed installer package
# (.github/actions/testflight-mac). Runs on a Mac. Nothing in it is specific to
# Xoria: the app comes in as arguments.
#
#   macos_app_store.sh check <folder> <bundle id> [--game-center]
#       Checks the unsigned app (tools/ci/check_mac_app.py); --game-center
#       also requires the GameCenterKit add-on's Mac library in it.
#   macos_app_store.sh sign <folder> <bundle id> <profile> <team id> <keychain> <out.pkg> <app name>
#       Renames the bundle <app name>.app (and the name the system shows),
#       embeds the provisioning profile, signs the app with the Apple
#       Distribution identity in <keychain> (keeping the entitlements Godot
#       gave it, plus the app and team identifiers a TestFlight build needs,
#       and Game Center when the app carries the GameCenterKit add-on) and
#       builds <out.pkg> signed with the Mac Installer Distribution identity.
#
# The profile must be a Mac App Store profile for <bundle id> from the same
# team, with Game Center when the app uses it; the script stops if it isn't.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

die() { echo "::error::$*" >&2; exit 1; }

cmd="${1:-}"
case "$cmd" in
  check)
    [ $# -eq 3 ] || { [ $# -eq 4 ] && [ "$4" = "--game-center" ]; } \
      || die "usage: $0 check <folder> <bundle id> [--game-center]"
    python3 "$HERE/check_mac_app.py" "$2" --bundle-id "$3" ${4:+"$4"}
    ;;

  sign)
    [ $# -eq 8 ] || die "usage: $0 sign <folder> <bundle id> <profile> <team id> <keychain> <out.pkg> <app name>"
    folder="$2"; BUNDLE_ID="$3"; profile="$4"; team="$5"; keychain="$6"; out="$7"; name="$8"
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT

    python3 "$HERE/check_mac_app.py" "$folder" --bundle-id "$BUNDLE_ID" --entitlements "$work/entitlements.plist"
    app="$(find "$folder" -maxdepth 1 -name '*.app' | head -n 1)"

    # Godot names the bundle after the project's full title; the store and
    # the Applications folder show the app by its short name.
    if [ "$app" != "$folder/$name.app" ]; then
      mv "$app" "$folder/$name.app"
      app="$folder/$name.app"
    fi
    plist="$app/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleName $name" "$plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $name" "$plist"

    # The profile must be for this app and team, or App Store Connect
    # refuses the build after the upload.
    security cms -D -i "$profile" > "$work/profile.plist"
    profile_app_id="$(/usr/libexec/PlistBuddy -c "Print :Entitlements:com.apple.application-identifier" "$work/profile.plist")"
    [ "$profile_app_id" = "$team.$BUNDLE_ID" ] \
      || die "The provisioning profile is for $profile_app_id, not $team.$BUNDLE_ID"
    if /usr/libexec/PlistBuddy -c "Print :ProvisionedDevices" "$work/profile.plist" > /dev/null 2>&1; then
      die "The provisioning profile lists devices: it is a development profile, not Mac App Store"
    fi
    # An app with the GameCenterKit add-on's Mac library (Godot copies it to
    # Contents/Frameworks) signs in to Game Center only with the entitlement,
    # and the profile has to allow it.
    game_center=false
    if compgen -G "$app/Contents/Frameworks/libgamecenter.macos.*.dylib" > /dev/null; then
      game_center=true
      gc="$(/usr/libexec/PlistBuddy -c "Print :Entitlements:com.apple.developer.game-center" "$work/profile.plist" 2>/dev/null || true)"
      [ "$gc" = "true" ] \
        || die "The provisioning profile has no Game Center: turn it on for the App ID $BUNDLE_ID and fetch the profile again"
    fi
    cp "$profile" "$app/Contents/embedded.provisionprofile"

    # TestFlight needs the app and team identifiers in the signature too.
    ent="$work/entitlements.plist"
    if [ "$game_center" = true ]; then
      /usr/libexec/PlistBuddy -c "Add :com.apple.developer.game-center bool true" "$ent"
    fi
    /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $team.$BUNDLE_ID" "$ent"
    /usr/libexec/PlistBuddy -c "Add :com.apple.developer.team-identifier string $team" "$ent"

    # Godot writes the Pictures, Music and Movies folder access as
    # com.apple.security.files.<folder>.*, which App Store Connect refuses
    # (error 90285). Apple's keys for those folders are
    # com.apple.security.assets.<folder>.*, so swap them before signing.
    for folder in pictures music movies; do
      for access in read-only read-write; do
        wrong="com.apple.security.files.$folder.$access"
        if /usr/libexec/PlistBuddy -c "Print :$wrong" "$ent" > /dev/null 2>&1; then
          /usr/libexec/PlistBuddy -c "Delete :$wrong" "$ent"
          /usr/libexec/PlistBuddy -c "Add :com.apple.security.assets.$folder.$access bool true" "$ent"
        fi
      done
    done

    app_identity="$(security find-identity -v -p codesigning "$keychain" \
      | grep -E '"(Apple Distribution|3rd Party Mac Developer Application): .*\('"$team"'\)"' \
      | head -n 1 | awk '{print $2}')"
    installer_identity="$(security find-identity -v "$keychain" \
      | grep -E '"(3rd Party Mac Developer Installer|Mac Installer Distribution): .*\('"$team"'\)"' \
      | head -n 1 | awk '{print $2}')"
    [ -n "$app_identity" ] || die "No Apple Distribution certificate for team $team in the keychain"
    [ -n "$installer_identity" ] || die "No Mac Installer Distribution certificate for team $team in the keychain"

    # Nested code first, then the app. Libraries get no entitlements; a helper
    # program beside the app's own takes over the app's sandbox, and may ask
    # for nothing else.
    main="$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$plist")"
    find "$app/Contents/MacOS" -type f ! -name "$main" -print0 \
      | while IFS= read -r -d '' helper; do
          codesign --force --sign "$app_identity" --keychain "$keychain" \
            --entitlements "$HERE/sandboxed_helper.entitlements" "$helper"
        done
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
    die "usage: $0 check <folder> <bundle id> [--game-center] | sign <folder> <bundle id> <profile> <team id> <keychain> <out.pkg> <app name>"
    ;;
esac
