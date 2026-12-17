#!/usr/bin/env bash
# Times every test script on its own and prints "seconds path" lines, the
# format of tools/ci/test_weights.txt. Run from the project folder.
for f in $(find tests -name 'test_*.gd' | sort); do
  s=$(date +%s)
  godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig= -gtest=res://$f -gexit > /dev/null 2>&1
  echo "$(( $(date +%s) - s )) $f"
done
