#!/bin/bash
#
# Build and sign bin/yabai.app.
#
# macOS gives the Accessibility permission to the app. An upgrade that replaces the
# app at the same path, with the same signing identity, keeps the permission.
#
#   YABAI_SIGN_IDENTITY   see build-signed.sh

set -euo pipefail

cd "$(dirname "$0")/.."

./scripts/build-signed.sh

app="bin/yabai.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp bin/yabai "$contents/MacOS/yabai"
cp doc/yabai.1 LICENSE.txt "$contents/Resources/"

iconset="bin/yabai.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" assets/icon.png --out "$iconset/icon_${size}x${size}.png" > /dev/null
    sips -z $((size * 2)) $((size * 2)) assets/icon.png --out "$iconset/icon_${size}x${size}@2x.png" > /dev/null
done
iconutil --convert icns --output "$contents/Resources/yabai.icns" "$iconset"
rm -r "$iconset"

# "yabai-v8.0.0 (staticpast)" gives the version 8.0.0.
version="$(./bin/yabai --version | sed -E 's/^yabai-v([0-9.]+) .*$/\1/')"

# LSUIElement keeps yabai out of the Dock and the app switcher.
plist="$contents/Info.plist"
cp assets/Info.plist "$plist"
plutil -insert CFBundleShortVersionString -string "$version" "$plist"
plutil -insert CFBundleVersion -string "$version" "$plist"
plutil -insert CFBundleIconFile -string yabai "$plist"

# macOS shows a localized name only if the name in Info.plist is the name of the file. The file stays
# yabai.app, because the service file and the command link have its path.
plutil -insert CFBundleDisplayName -string yabai "$plist"
plutil -insert LSHasLocalizedDisplayName -bool true "$plist"
mkdir -p "$contents/Resources/en.lproj"
cat > "$contents/Resources/en.lproj/InfoPlist.strings" <<STRINGS
"CFBundleDisplayName" = "Yabai by Staticpast";
"CFBundleName" = "Yabai by Staticpast";
STRINGS
plutil -insert LSMinimumSystemVersion -string 27.0 "$plist"
plutil -insert LSUIElement -bool true "$plist"

codesign --force --timestamp --options runtime --sign "${YABAI_SIGN_IDENTITY:-Developer ID Application}" "$app"
codesign --verify --strict --deep "$app"

echo "Built $app $version"
