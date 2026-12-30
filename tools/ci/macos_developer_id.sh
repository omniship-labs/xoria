#!/usr/bin/env bash
# Signs a Mac app with a Developer ID Application certificate and has Apple
# notarize it, so people who download it from the web open it like any other
# app (no right-click and Open). Runs on a Mac (.github/actions/mac-notarize). It names no
# app or team, so any project's Mac app can use it.
#
#   macos_developer_id.sh sign <app> <team id> <keychain>
#       Signs nested code, then the app, with the "Developer ID Application"
#       identity for <team id> in <keychain>, with the hardened runtime and a
#       secure timestamp (both required for notarization). The app keeps the
#       entitlements its export gave it, minus the ones notarization refuses
#       (tools/ci/developer_id_entitlements.py).
#   macos_developer_id.sh notarize <app> <key.p8> <key id> <issuer id>
#       Sends the signed app to Apple's notary service with an App Store
#       Connect API key, waits for the answer, prints Apple's log if it is
#       refused, then staples the ticket to the app so it opens offline too.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
NOTARY_TIMEOUT="${NOTARY_TIMEOUT:-20m}"

die() { echo "::error::$*" >&2; exit 1; }

cmd="${1:-}"
case "$cmd" in
  sign)
    [ $# -eq 4 ] || die "usage: $0 sign <app> <team id> <keychain>"
    app="$2"; team="$3"; keychain="$4"
    [ -d "$app" ] || die "No app at $app"
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT

    python3 "$HERE/developer_id_entitlements.py" "$app" "$work/entitlements.plist"

    identity="$(security find-identity -v -p codesigning "$keychain" \
      | grep -E '"Developer ID Application: .*\('"$team"'\)"' \
      | head -n 1 | awk '{print $2}')"
    [ -n "$identity" ] || die "No Developer ID Application certificate for team $team in the keychain"

    sign=(codesign --force --timestamp --options runtime --sign "$identity" --keychain "$keychain")

    # Nested code first, deepest first (libraries and helper programs get no
    # entitlements), then the app itself.
    main="$(plutil -extract CFBundleExecutable raw -o - "$app/Contents/Info.plist")"
    find "$app/Contents" -depth \( -name '*.dylib' -o -name '*.framework' \
      -o -path "$app/Contents/MacOS/*" -type f ! -name "$main" \) -print0 \
      | while IFS= read -r -d '' nested; do
          "${sign[@]}" "$nested"
        done
    "${sign[@]}" --entitlements "$work/entitlements.plist" "$app"
    codesign --verify --strict --deep --verbose=2 "$app"
    echo "Signed with these entitlements:"
    codesign -d --entitlements - --xml "$app" 2>/dev/null | plutil -convert xml1 -o - - || true
    ;;

  notarize)
    [ $# -eq 5 ] || die "usage: $0 notarize <app> <key.p8> <key id> <issuer id>"
    app="$2"; key="$3"; key_id="$4"; issuer="$5"
    [ -d "$app" ] || die "No app at $app"
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT
    auth=(--key "$key" --key-id "$key_id" --issuer "$issuer")

    # The notary service takes a zip, a disk image or a package.
    ditto -c -k --sequesterRsrc --keepParent "$app" "$work/submit.zip"
    xcrun notarytool submit "$work/submit.zip" "${auth[@]}" \
      --wait --timeout "$NOTARY_TIMEOUT" --output-format json > "$work/result.json" || true
    cat "$work/result.json"
    status="$(plutil -extract status raw -o - "$work/result.json" 2>/dev/null || true)"
    id="$(plutil -extract id raw -o - "$work/result.json" 2>/dev/null || true)"
    if [ "$status" != "Accepted" ]; then
      if [ -n "$id" ]; then
        xcrun notarytool log "$id" "${auth[@]}" || true
      fi
      die "Apple's notary service answered '${status:-no answer}' (submission ${id:-none})"
    fi

    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    # Gatekeeper's own check, as a downloaded copy would get it.
    spctl --assess --type execute --verbose=2 "$app"
    ;;

  *)
    die "usage: $0 sign <app> <team id> <keychain> | notarize <app> <key.p8> <key id> <issuer id>"
    ;;
esac
