#!/bin/bash
#
# Install yabai on this Mac, then restart the service.
# Without an argument, build and sign this checkout first.
#
# Usage: install-local.sh [path of a signed binary]
#
#   YABAI_SIGN_IDENTITY   see build-signed.sh
#   YABAI_INSTALL_PATH    path of the installed binary

set -euo pipefail

target="${YABAI_INSTALL_PATH:-/opt/homebrew/bin/yabai}"
binary="${1:+$(realpath "$1")}"

cd "$(dirname "$0")/.."

if [ -L "$target" ]; then
    echo "error: $target is a symlink. Run 'brew uninstall yabai' first." >&2
    exit 1
fi

if [ -z "$binary" ]; then
    ./scripts/build-signed.sh
    binary="bin/yabai"
fi

codesign --verify --strict "$binary"

# Replace the file with a rename. macOS can kill a process if its signed binary changes in place.
staged="$(mktemp "$target.XXXXXX")"
trap 'rm -f "$staged"' EXIT
cp "$binary" "$staged"
chmod 755 "$staged"
mv -f "$staged" "$target"

if pgrep -x yabai > /dev/null; then
    "$target" --restart-service
else
    "$target" --start-service
fi

echo "Installed $("$target" --version) ($(git rev-parse --short HEAD)) to $target"
