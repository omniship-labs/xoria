#!/usr/bin/env bash
# On a Mac: starts the Bluetooth program from inside a sandbox like the Mac App
# Store app's, signed the way tools/ci/macos_app_store.sh signs it.
#
#   tests/bluetooth/mac_sandbox.sh <the xoria-bluetooth program>
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
tools="$here/../../tools/ci"
app="$(mktemp -d)/Sandboxed.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.omniship.xoria.sandboxtest</string>
<key>CFBundleExecutable</key><string>sandboxed</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSBluetoothAlwaysUsageDescription</key><string>A test.</string>
</dict></plist>
P
cat > "$app/../app.entitlements" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.network.client</key><true/>
<key>com.apple.security.device.bluetooth</key><true/>
</dict></plist>
P
xcrun clang -Wall -o "$app/Contents/MacOS/sandboxed" "$here/sandboxed.c"
cp "$1" "$app/Contents/MacOS/xoria-bluetooth"
codesign --force --sign - --entitlements "$tools/sandboxed_helper.entitlements" "$app/Contents/MacOS/xoria-bluetooth"
codesign --force --sign - --entitlements "$app/../app.entitlements" "$app"
codesign --verify --strict --deep "$app"
python3 "$here/run.py" "$app/Contents/MacOS/sandboxed" --start --pipe
