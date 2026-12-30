#!/usr/bin/env bash
# Compiles the parts of the Android app's native code that need no Android,
# with their test, and runs it. Needs kotlinc and Java (GitHub's Linux runners
# have both); KOTLINC names another kotlinc.
set -euo pipefail
cd "$(dirname "$0")/../.."
code=addons/xoria_native/android
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
"${KOTLINC:-kotlinc}" -nowarn -include-runtime -d "$out/test.jar" \
  "$code/XoriaOutbox.kt" "$code/XoriaLinks.kt" "$code/XoriaBleWire.kt" tests/android/XoriaNativeTest.kt
java -cp "$out/test.jar" XoriaNativeTestKt
