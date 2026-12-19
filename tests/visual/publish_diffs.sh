#!/usr/bin/env bash
# Adds a folder of diff images to the orphan branch visual-diffs through the
# GitHub API, so the PR comment can show them from raw.githubusercontent.com.
#
#   publish_diffs.sh IMAGES_DIR DEST_PATH MESSAGE
#
# Needs GH_TOKEN (contents: write) and GITHUB_REPOSITORY. It sends only the new
# images and builds the commit on top of the branch's current tree, so nothing
# is downloaded: the branch keeps every run's images, and fetching them took
# about two minutes. Retries if another run moved the branch meanwhile.
set -euo pipefail

dir=$1 dest=$2 message=$3
repo=$GITHUB_REPOSITORY

# Upload each image once, as a blob.
entries='[]'
for f in "$dir"/*.png; do
  sha=$(base64 -w0 "$f" | jq -Rs '{content: ., encoding: "base64"}' \
    | gh api "repos/$repo/git/blobs" --input - --jq .sha)
  entries=$(jq --arg path "$dest/$(basename "$f")" --arg sha "$sha" \
    '. + [{path: $path, mode: "100644", type: "blob", sha: $sha}]' <<< "$entries")
done

for attempt in 1 2 3; do
  tip=$(gh api "repos/$repo/git/ref/heads/visual-diffs" --jq .object.sha 2>/dev/null || true)
  if [ -n "$tip" ]; then
    base=$(gh api "repos/$repo/git/commits/$tip" --jq .tree.sha)
    tree=$(jq -n --arg base "$base" --argjson tree "$entries" '{base_tree: $base, tree: $tree}' \
      | gh api "repos/$repo/git/trees" --input - --jq .sha)
    commit=$(jq -n --arg m "$message" --arg t "$tree" --arg p "$tip" '{message: $m, tree: $t, parents: [$p]}' \
      | gh api "repos/$repo/git/commits" --input - --jq .sha)
    # Not forced: fails if another run moved the branch, and then we retry.
    if gh api -X PATCH "repos/$repo/git/refs/heads/visual-diffs" -f sha="$commit" -F force=false > /dev/null; then
      exit 0
    fi
  else
    tree=$(jq -n --argjson tree "$entries" '{tree: $tree}' | gh api "repos/$repo/git/trees" --input - --jq .sha)
    commit=$(jq -n --arg m "$message" --arg t "$tree" '{message: $m, tree: $t, parents: []}' \
      | gh api "repos/$repo/git/commits" --input - --jq .sha)
    if gh api "repos/$repo/git/refs" -f ref=refs/heads/visual-diffs -f sha="$commit" > /dev/null; then
      exit 0
    fi
  fi
  echo "visual-diffs moved, trying again ($attempt)"
  sleep 2
done
echo "::warning::Could not update visual-diffs"
exit 1
