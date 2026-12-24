#!/usr/bin/env bash
# Xcode steps shared by the iPhone check on pull requests (build-xoria.yml, job
# ios-check) and the TestFlight upload (.github/actions/testflight-iphone).
# Runs on a Mac.
#
#   ios_xcode.sh use-newest
#       Selects the newest Xcode on the machine. The newest SDK makes the app
#       native on the newest devices (iPhone Duo needs the iOS 27.1 SDK).
#   ios_xcode.sh build-unsigned <folder with Xoria.xcodeproj>
#       Compiles the project for iPhone without signing it.
set -euo pipefail

case "${1:-}" in
  use-newest)
    xcode=$(find /Applications -maxdepth 1 -name 'Xcode_*.app' | sort -V | tail -n 1)
    [ -n "$xcode" ] || { echo "::error::No Xcode in /Applications"; exit 1; }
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
