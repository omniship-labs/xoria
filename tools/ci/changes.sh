#!/usr/bin/env bash
# Decides what a pull request needs, from the files it changes, and writes
# docs_only and ai_changed (true or false) to $GITHUB_OUTPUT.
#
# Run on the PR's merge commit (actions/checkout, fetch-depth 2), so HEAD^1 is
# the base. Anything that is not a pull request (push to main, manual run)
# runs everything, except that a push to main skips the iPhone check and the
# Play bundle.
#
#   docs_only   every changed file is documentation or the info site, so the
#               Godot tests and the exports can't be affected.
#   ai_changed  something the computer players depend on changed (the shared
#               rules in core/, their tests, the CI test setup), so the slow
#               AI ladder test must run.
#   ios_changed something the iPhone build depends on changed (export
#               presets, project settings, plugins, the build workflows), so
#               the Mac-only iOS check must run. macOS runners are scarce, so
#               a pull request that doesn't touch these skips it.
#               So does main: the pull request already ran it, and every
#               nightly compiles the project anyway (testflight.yml).
#   android_changed something the Google Play bundle depends on changed
#               (export presets, project settings, plugins, the build
#               workflows), so the slower Gradle export runs on the PR too.
#               Main skips it too: the pull request already ran it, and every
#               nightly builds the bundle anyway.
set -euo pipefail

out="${GITHUB_OUTPUT:-/dev/stdout}"

if [ "${GITHUB_EVENT_NAME:-}" != "pull_request" ]; then
  echo "docs_only=false" >> "$out"
  echo "ai_changed=true" >> "$out"
  if [ "${GITHUB_EVENT_NAME:-}" = "push" ]; then
    echo "ios_changed=false" >> "$out"
    echo "android_changed=false" >> "$out"
  else
    echo "ios_changed=true" >> "$out"
    echo "android_changed=true" >> "$out"
  fi
  exit 0
fi

files=$(git diff --name-only HEAD^1 HEAD)
echo "Changed files:"; echo "$files"

docs_only=true
ai_changed=false
ios_changed=false
android_changed=false
while IFS= read -r f; do
  [ -z "$f" ] && continue
  case "$f" in
    docs/*|site/*|*.md|LICENSE|.github/ISSUE_TEMPLATE/*) ;;
    *) docs_only=false ;;
  esac
  case "$f" in
    core/*|tests/ai/*|tools/ci/*|.github/workflows/build.yml|.github/workflows/tests.yml|project.godot) ai_changed=true ;;
  esac
  case "$f" in
    export_presets.cfg|project.godot|addons/*|*.gdextension|ios/*|tools/ios/*|tools/ci/fetch_game_center.sh|tools/ci/ios_xcode.sh|tools/ci/mac_icon.sh|assets/ui/logo/icon-ios*|\
    .github/workflows/build.yml|.github/workflows/build-xoria.yml|.github/workflows/testflight.yml|.github/actions/testflight-iphone/*|docs/phones.md) ios_changed=true ;;
  esac
  case "$f" in
    export_presets.cfg|project.godot|addons/*|*.gdextension|android/*|net/play_games_ids.gd|tools/ci/*_play_games.sh|tools/ci/check_android_native.sh|.github/actions/setup-godot/*|\
    .github/workflows/build.yml|.github/workflows/build-xoria.yml|.github/workflows/google-play.yml) android_changed=true ;;
  esac
done <<< "$files"

echo "docs_only=$docs_only" >> "$out"
echo "ai_changed=$ai_changed" >> "$out"
echo "ios_changed=$ios_changed" >> "$out"
echo "android_changed=$android_changed" >> "$out"
