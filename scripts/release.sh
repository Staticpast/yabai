#!/bin/bash
#
# Test, build and sign yabai, and publish it as a GitHub release.
# A commit gets one release. After each run, bin/yabai is the released binary of the current commit.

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
    mkdir -p bin
    gh release download "$tag" --repo "$repo" --pattern "$archive" --dir bin --clobber
    tar -xzf "bin/$archive" -C bin yabai
    exit 0
fi

make -C tests
./scripts/build-signed.sh

version="$(./bin/yabai --version | sed 's/^yabai-//')"
last="$(git tag --list "$version-staticpast.*" --sort=-version:refname | head -n 1)"
number="${last##*.}"
tag="$version-staticpast.$((${number:-0} + 1))"

tar -czf "bin/$archive" -C bin yabai -C ../doc yabai.1 -C .. LICENSE.txt

gh release create "$tag" "bin/$archive" --repo "$repo" --target "$commit" --title "yabai $tag" --generate-notes --latest
