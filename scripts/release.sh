#!/bin/bash
#
# Build and sign yabai, and create a draft GitHub release with the archive.
# Review the draft on GitHub, then publish it. GitHub creates the tag at that point.

set -euo pipefail

cd "$(dirname "$0")/.."

repo="Staticpast/yabai"
archive="yabai-staticpast.tar.gz"

git fetch --quiet origin staticpast
commit="$(git rev-parse HEAD)"

if [ -n "$(git status --porcelain)" ] || [ "$commit" != "$(git rev-parse origin/staticpast)" ]; then
    echo "error: release from a clean checkout of origin/staticpast." >&2
    exit 1
fi

./scripts/build-signed.sh

version="$(./bin/yabai --version | sed 's/^yabai-//')"
count="$(gh release list --repo "$repo" --limit 1000 --json tagName --jq "[.[] | select(.tagName | startswith(\"$version-staticpast.\"))] | length")"
tag="$version-staticpast.$((count + 1))"

tar -czf "bin/$archive" -C bin yabai -C ../doc yabai.1 -C .. LICENSE.txt

gh release create "$tag" "bin/$archive" --repo "$repo" --target "$commit" --title "yabai $tag" --generate-notes --draft
