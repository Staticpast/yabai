#!/bin/bash
#
# Build and sign yabai, and publish it as a GitHub release.
# Does nothing when the current commit already has a release.

set -euo pipefail

cd "$(dirname "$0")/.."

repo="Staticpast/yabai"
archive="yabai-staticpast.tar.gz"

fail() { echo "error: $*" >&2; exit 1; }

[ "$(git branch --show-current)" = staticpast ] || fail "release from staticpast."
[ -z "$(git status --porcelain)" ] || fail "commit or stash local changes first."
git fetch --quiet --tags origin
commit="$(git rev-parse HEAD)"
[ "$commit" = "$(git rev-parse refs/remotes/origin/staticpast)" ] || fail "staticpast does not match origin/staticpast. Pull or push first."

tag="$(git tag --points-at HEAD --list 'v*-staticpast.*')"
if [ -n "$tag" ]; then
    echo "This commit already has release $tag."
    exit 0
fi

./scripts/build-signed.sh

version="$(./bin/yabai --version | sed 's/^yabai-//')"
last="$(git tag --list "$version-staticpast.*" --sort=-version:refname | head -n 1)"
number="${last##*.}"
tag="$version-staticpast.$((${number:-0} + 1))"

tar -czf "bin/$archive" -C bin yabai -C ../doc yabai.1 -C .. LICENSE.txt

gh release create "$tag" "bin/$archive" --repo "$repo" --target "$commit" --title "yabai $tag" --generate-notes --latest
