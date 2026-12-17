#!/usr/bin/env bash
# Decides what a pull request needs, from the files it changes, and writes
# docs_only and ai_changed (true or false) to $GITHUB_OUTPUT.
#
# Run on the PR's merge commit (actions/checkout, fetch-depth 2), so HEAD^1 is
# the base. Anything that is not a pull request (push to main, manual run)
# runs everything.
#
#   docs_only   every changed file is documentation or the info site, so the
#               Godot tests and the exports can't be affected.
#   ai_changed  something the computer players depend on changed (the shared
#               rules in core/, their tests, the CI test setup), so the slow
#               AI ladder test must run.
set -euo pipefail

out="${GITHUB_OUTPUT:-/dev/stdout}"

if [ "${GITHUB_EVENT_NAME:-}" != "pull_request" ]; then
  echo "docs_only=false" >> "$out"
  echo "ai_changed=true" >> "$out"
  exit 0
fi

files=$(git diff --name-only HEAD^1 HEAD)
echo "Changed files:"; echo "$files"

docs_only=true
ai_changed=false
while IFS= read -r f; do
  [ -z "$f" ] && continue
  case "$f" in
    docs/*|site/*|*.md|LICENSE|.github/ISSUE_TEMPLATE/*) ;;
    *) docs_only=false ;;
  esac
  case "$f" in
    core/*|tests/ai/*|tools/ci/*|.github/workflows/build.yml|project.godot) ai_changed=true ;;
  esac
done <<< "$files"

echo "docs_only=$docs_only" >> "$out"
echo "ai_changed=$ai_changed" >> "$out"
