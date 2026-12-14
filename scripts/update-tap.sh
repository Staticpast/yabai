#!/bin/bash
#
# Point the Homebrew formula in Staticpast/homebrew-tap at a release.
# Does nothing when the formula already has that release.
#
# Usage: update-tap.sh <tag> <path of the released archive>

set -euo pipefail

tag="$1"
archive="$2"

url="https://github.com/Staticpast/yabai/releases/download/$tag/$(basename "$archive")"
sha256="$(shasum -a 256 "$archive" | cut -d ' ' -f 1)"

tap="$(mktemp -d)"
trap 'rm -rf "$tap"' EXIT
git clone --quiet --depth 1 git@github.com:Staticpast/homebrew-tap.git "$tap"

formula="$tap/Formula/yabai.rb"
sed -i '' -E -e "s|^  url \".*\"$|  url \"$url\"|" -e "s|^  sha256 \".*\"$|  sha256 \"$sha256\"|" "$formula"
grep -qF "\"$url\"" "$formula" && grep -qF "\"$sha256\"" "$formula" || { echo "error: cannot set the url and sha256 in Formula/yabai.rb." >&2; exit 1; }

if git -C "$tap" diff --quiet; then
    echo "The Homebrew formula already has $tag."
    exit 0
fi

git -C "$tap" commit --quiet --message "yabai: update to ${tag#v}" Formula/yabai.rb
git -C "$tap" push --quiet
echo "Updated the Homebrew formula to $tag."
