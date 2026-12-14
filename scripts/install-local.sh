#!/bin/bash
#
# Build, sign and install yabai from this checkout, then restart the service.
#
# The default identity is the Developer ID Application certificate in the keychain.
# A stable identity lets macOS keep the Accessibility permission between builds.
#
#   YABAI_SIGN_IDENTITY   certificate name or SHA-1 hash
#   YABAI_INSTALL_PATH    path of the installed binary

set -euo pipefail

identity="${YABAI_SIGN_IDENTITY:-Developer ID Application}"
target="${YABAI_INSTALL_PATH:-/opt/homebrew/bin/yabai}"

cd "$(dirname "$0")/.."

if [ -L "$target" ]; then
    echo "error: $target is a symlink. Run 'brew uninstall yabai' first." >&2
    exit 1
fi

make -j1 install
codesign --force --timestamp --options runtime --sign "$identity" bin/yabai
codesign --verify --strict bin/yabai

# Replace the file with a rename. macOS can kill a process if its signed binary changes in place.
staged="$(mktemp "$target.XXXXXX")"
trap 'rm -f "$staged"' EXIT
cp bin/yabai "$staged"
chmod 755 "$staged"
mv -f "$staged" "$target"

if pgrep -x yabai > /dev/null; then
    "$target" --restart-service
else
    "$target" --start-service
fi

echo "Installed $("$target" --version) ($(git rev-parse --short HEAD)) to $target"
