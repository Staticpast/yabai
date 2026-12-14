#!/bin/bash
#
# Install yabai.app on this Mac, link the yabai command to it, then start the service.
# Without an argument, build and sign this checkout first.
#
# Usage: install-local.sh [path of a signed yabai.app]
#
#   YABAI_SIGN_IDENTITY   see build-signed.sh

set -euo pipefail

target="/Applications/yabai.app"
executable="$target/Contents/MacOS/yabai"
link="/opt/homebrew/bin/yabai"
service="$HOME/Library/LaunchAgents/com.staticpast.yabai.plist"
app="${1:+$(realpath "$1")}"

cd "$(dirname "$0")/.."

fail() { echo "error: $*" >&2; exit 1; }

[ ! -e /opt/homebrew/Caskroom/yabai ] || fail "Homebrew manages $target. Run 'brew uninstall --cask yabai' first."
if [ -L "$link" ] && [ "$(readlink "$link")" != "$executable" ]; then
    fail "$link is a link to $(readlink "$link"). Run 'brew uninstall yabai' first."
fi

if [ -z "$app" ]; then
    ./scripts/build-app.sh
    app="bin/yabai.app"
fi

codesign --verify --strict --deep "$app"

# A service file from before the app starts the old binary. Remove it. --start-service writes a new one.
if [ -f "$service" ] && [ "$(plutil -extract ProgramArguments.0 raw "$service")" != "$executable" ]; then
    launchctl bootout "gui/$(id -u)/com.staticpast.yabai" 2> /dev/null || true
    rm "$service"
fi

# Copy to the same volume first, so that the app is missing only for a moment.
staged="$(mktemp -d /Applications/.yabai.XXXXXX)"
trap 'rm -rf "$staged"' EXIT
ditto "$app" "$staged/yabai.app"
rm -rf "$target"
mv "$staged/yabai.app" "$target"
ln -sf "$executable" "$link"

if launchctl print "gui/$(id -u)/com.staticpast.yabai" > /dev/null 2>&1; then
    "$link" --restart-service
else
    "$link" --start-service
fi

echo "Installed $("$link" --version) ($(git rev-parse --short HEAD)) to $target"
