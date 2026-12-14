#!/bin/bash
#
# Point the Homebrew cask in Staticpast/homebrew-tap at a release.
# Does nothing when the cask already has that release.
#
# Usage: update-tap.sh <tag> <path of the released app archive>

set -euo pipefail

tag="$1"
archive="$2"
scripts="$(cd "$(dirname "$0")" && pwd)"

tap="$(mktemp -d)"
trap 'rm -rf "$tap"' EXIT
git clone --quiet --depth 1 git@github.com:Staticpast/homebrew-tap.git "$tap"

mkdir -p "$tap/Casks"
"$scripts/write-cask.sh" "$tag" "$archive" > "$tap/Casks/yabai.rb"

# Versions before 8.2.0 were a formula. Two packages with one name are ambiguous.
git -C "$tap" rm --quiet --ignore-unmatch Formula/yabai.rb
git -C "$tap" add Casks/yabai.rb

if git -C "$tap" diff --cached --quiet; then
    echo "The Homebrew cask already has $tag."
    exit 0
fi

git -C "$tap" commit --quiet --message "yabai: update to ${tag#v}"
git -C "$tap" push --quiet
echo "Updated the Homebrew cask to $tag."
