#!/usr/bin/env bash
# Builds the small Bluetooth program (native/bluetooth) and puts it beside an
# exported game, where the game looks for it (net/bluetooth_helper.gd).
#
#   tools/ci/build_bluetooth.sh windows build/windows
#   tools/ci/build_bluetooth.sh linux build/linux
#   tools/ci/build_bluetooth.sh mac Xoria.app/Contents/MacOS   (on a Mac, before signing)
#
# Needs Rust, and on Debian or Ubuntu gcc-mingw-w64-x86-64 for windows, or
# libdbus-1-dev and pkg-config for linux.
set -euo pipefail

here="$(cd "$(dirname "$0")/../../native/bluetooth" && pwd)"
if [ "$1" = mac ]; then
  work="$(mktemp -d)"
  trap 'rm -rf "$work"' EXIT
  for arch in arm64-apple-macosx11.0 x86_64-apple-macosx10.15; do
    xcrun --sdk macosx swiftc -O -target "$arch" -o "$work/$arch" \
      "$here/mac/main.swift" "$here/../../addons/xoria_native/ios/XoriaBle.swift" \
      -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$here/mac/Info.plist"
  done
  lipo -create -output "$2/xoria-bluetooth" "$work"/*-apple-*
  codesign --force --sign - "$2/xoria-bluetooth"
  ls -la "$2/xoria-bluetooth"
  exit
fi

case "$1" in
  windows) triple=x86_64-pc-windows-gnu; file=xoria-bluetooth.exe ;;
  linux) triple=x86_64-unknown-linux-gnu; file=xoria-bluetooth ;;
  *) echo "windows, linux or mac, not $1" >&2; exit 1 ;;
esac
target="${CARGO_TARGET_DIR:-$here/target}"
rustup target add "$triple"
cargo build --release --locked --target "$triple" --manifest-path "$here/Cargo.toml" --target-dir "$target"
cp "$target/$triple/release/$file" "$2/$file"
python3 "$(dirname "$0")/crate_licenses.py" "$here/Cargo.toml" "$triple" > "$2/xoria-bluetooth-licenses.txt"
ls -la "$2/$file"
