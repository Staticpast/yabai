#!/bin/bash
#
# Test, build, sign and notarize yabai, publish it as a GitHub release, and update the Homebrew formula.
# A commit gets one release. After each run, bin/yabai is the released binary of the current commit.
# If the formula update fails, run the script again.

set -euo pipefail

cd "$(dirname "$0")/.."

repo="Staticpast/yabai"
archive="yabai-staticpast.tar.gz"
app_archive="yabai-staticpast.zip"

fail() { echo "error: $*" >&2; exit 1; }

[ "$(git branch --show-current)" = staticpast ] || fail "release from staticpast."
[ -z "$(git status --porcelain)" ] || fail "commit or stash local changes first."
git fetch --quiet --tags origin
commit="$(git rev-parse HEAD)"
[ "$commit" = "$(git rev-parse refs/remotes/origin/staticpast)" ] || fail "staticpast does not match origin/staticpast. Pull or push first."

tag="$(git tag --points-at HEAD --list 'v*')"
if [ -n "$tag" ]; then
    echo "This commit already has release $tag."
    mkdir -p bin
    gh release download "$tag" --repo "$repo" --pattern "$archive" --dir bin --clobber
    tar -xzf "bin/$archive" -C bin yabai
    ./scripts/update-tap.sh "$tag" "bin/$archive"
    exit 0
fi

make -C tests
./scripts/build-app.sh

# "yabai-v8.0.0 (staticpast)" gives the tag v8.0.0.
tag="$(./bin/yabai --version | sed -E 's/^yabai-(v[0-9.]+) .*$/\1/')"
[ -z "$(git ls-remote --tags origin "refs/tags/$tag")" ] || fail "$tag is already released. Raise the version in src/yabai.c."

./scripts/notarize-app.sh
tar -czf "bin/$archive" -C bin yabai -C ../doc yabai.1 -C .. LICENSE.txt

gh release create "$tag" "bin/$archive" "bin/$app_archive" --repo "$repo" --target "$commit" --title "yabai $tag" --generate-notes --latest

./scripts/update-tap.sh "$tag" "bin/$archive"
