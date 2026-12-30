#!/usr/bin/env bash
# Builds the small Bluetooth program (native/bluetooth) and puts it beside an
# exported game, where the game looks for it (net/bluetooth_helper.gd).
#
#   tools/ci/build_bluetooth.sh windows build/windows
#   tools/ci/build_bluetooth.sh linux build/linux
#
# Needs Rust, and on Debian or Ubuntu gcc-mingw-w64-x86-64 for windows, or
# libdbus-1-dev and pkg-config for linux.
set -euo pipefail

case "$1" in
  windows) triple=x86_64-pc-windows-gnu; file=xoria-bluetooth.exe ;;
  linux) triple=x86_64-unknown-linux-gnu; file=xoria-bluetooth ;;
  *) echo "windows or linux, not $1" >&2; exit 1 ;;
esac
here="$(cd "$(dirname "$0")/../../native/bluetooth" && pwd)"
target="${CARGO_TARGET_DIR:-$here/target}"
rustup target add "$triple"
cargo build --release --locked --target "$triple" --manifest-path "$here/Cargo.toml" --target-dir "$target"
cp "$target/$triple/release/$file" "$2/$file"
python3 "$(dirname "$0")/crate_licenses.py" "$here/Cargo.toml" "$triple" > "$2/xoria-bluetooth-licenses.txt"
ls -la "$2/$file"
