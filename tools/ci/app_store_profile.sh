#!/usr/bin/env bash
# Fetches one App Store provisioning profile with the App Store Connect API key
# (.github/actions/testflight-iphone and testflight-mac). Runs on a Mac.
#
#   app_store_profile.sh <bundle id> <ios|macos> <name>
#       Saves it as $RUNNER_TEMP/<name>.mobileprovision, installs it where
#       Xcode looks, and prints the profile's own name as the last line.
#
# Needs KEY_ID, ISSUER_ID and KEY_PATH (the .p8 file) in the environment, and
# the team's certificate in a keychain (signing_keychain.sh).
set -euo pipefail

[ $# -eq 3 ] || { echo "usage: $0 <bundle id> <ios|macos> <name>" >&2; exit 2; }
: "${KEY_ID:?}" "${ISSUER_ID:?}" "${KEY_PATH:?}" "${RUNNER_TEMP:?}"
bundle_id=$1 platform=$2 name=$3

# Everything but the profile's name goes to stderr, which the log shows too.
{
  command -v fastlane > /dev/null || brew install fastlane
  # fastlane's key file holds the key's text itself (field "key"); it refuses a
  # path to the .p8.
  jq -n --arg id "$KEY_ID" --arg issuer "$ISSUER_ID" --rawfile key "$KEY_PATH" \
    '{key_id: $id, issuer_id: $issuer, key: $key, in_house: false}' > "$RUNNER_TEMP/asc_api_key.json"
  # fastlane sigh downloads the app's profile for the certificate in the
  # keychain, or makes one when none fits. It names every profile
  # .mobileprovision, Mac ones too, and refuses any other ending.
  fastlane run get_provisioning_profile \
    app_identifier:"$bundle_id" platform:"$platform" \
    api_key_path:"$RUNNER_TEMP/asc_api_key.json" \
    output_path:"$RUNNER_TEMP" filename:"$name.mobileprovision"
  security cms -D -i "$RUNNER_TEMP/$name.mobileprovision" > "$RUNNER_TEMP/$name-profile.plist"
} >&2
/usr/libexec/PlistBuddy -c 'Print :Name' "$RUNNER_TEMP/$name-profile.plist"
