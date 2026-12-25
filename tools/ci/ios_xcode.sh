#!/usr/bin/env bash
# Xcode steps shared by the iPhone check on pull requests (build-xoria.yml, job
# ios-check) and the TestFlight upload (.github/actions/testflight-iphone).
# Runs on a Mac.
#
#   ios_xcode.sh use-newest
#       Selects the newest finished Xcode on the machine, passing over betas and
#       release candidates, and stops when it is older than MIN_XCODE. The app
#       fills both of iPhone Duo's screens only when built with the iOS 27.1 SDK
#       or later; an older one leaves it in a phone-sized box.
#   ios_xcode.sh build-unsigned <folder with Xoria.xcodeproj>
#       Compiles the project for iPhone without signing it.
set -euo pipefail

MIN_XCODE=27.1
# Where to look (the tests point it elsewhere).
APPS=${XCODE_APPS:-/Applications}

# The newest finished Xcode. The machine also has links with plain names, such
# as Xcode_27.3.app, that lead to a release candidate, so links are followed
# before names are judged.
newest_xcode() {
  local app real
  for app in "$APPS"/Xcode_*.app; do
    [ -e "$app" ] || continue
    real=$(cd "$app" && pwd -P)
    case "$(basename "$real" | tr '[:upper:]' '[:lower:]')" in
      *beta* | *candidate* | *_rc*) ;;
      *) echo "$real" ;;
    esac
  done | sort -uV | tail -n 1
}

case "${1:-}" in
  use-newest)
    xcode=$(newest_xcode)
    [ -n "$xcode" ] || { echo "::error::No finished Xcode in $APPS"; exit 1; }
    version=$(basename "$xcode" .app)
    version=${version#Xcode_}
    if [ "$(printf '%s\n' "$MIN_XCODE" "$version" | sort -V | head -n 1)" != "$MIN_XCODE" ]; then
      echo "::error::The newest Xcode here is $version; the iPhone app needs $MIN_XCODE or later (runs-on: xcode-27)"
      exit 1
    fi
    sudo xcode-select -s "$xcode"
    echo "Using $xcode" >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
    ;;
  build-unsigned)
    cd "${2:?folder missing}"
    xcodebuild -version
    # pipefail: a failed build still fails here, though only its end is shown.
    xcodebuild -project Xoria.xcodeproj -scheme Xoria -configuration Release \
      -sdk iphoneos -destination 'generic/platform=iOS' \
      CODE_SIGNING_ALLOWED=NO build | tail -n 40
    ;;
  *)
    echo "usage: $0 use-newest | build-unsigned <folder>" >&2
    exit 2
    ;;
esac
