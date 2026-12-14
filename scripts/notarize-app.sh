#!/bin/bash
#
# Notarize bin/yabai.app, attach the ticket, and write bin/yabai-staticpast.zip.
# Run build-app.sh first. The upload goes to the notary service of Apple.
#
#   YABAI_NOTARY_PROFILE   keychain profile from "notarytool store-credentials", "yabai" by default

set -euo pipefail

cd "$(dirname "$0")/.."

profile="${YABAI_NOTARY_PROFILE:-yabai}"
app="bin/yabai.app"
archive="bin/yabai-staticpast.zip"

result="$(mktemp)"
trap 'rm -f "$result"' EXIT

rm -f "$archive"
ditto -c -k --keepParent "$app" "$archive"

# Some notarytool versions exit with 0 when Apple rejects the app. Check the status too.
xcrun notarytool submit "$archive" --keychain-profile "$profile" --wait --output-format json > "$result" || true
status="$(plutil -extract status raw -o - "$result" 2> /dev/null || true)"
if [ "$status" != Accepted ]; then
    rm -f "$archive"
    cat "$result" >&2
    id="$(plutil -extract id raw -o - "$result" 2> /dev/null || true)"
    [ -z "$id" ] || xcrun notarytool log "$id" --keychain-profile "$profile" >&2 || true
    echo "error: the notarization of $app did not succeed." >&2
    exit 1
fi

xcrun stapler staple -q "$app"
xcrun stapler validate -q "$app"
spctl --assess --type execute "$app"

# The first archive has no ticket. Archive the app again.
rm -f "$archive"
ditto -c -k --keepParent "$app" "$archive"

echo "Notarized $app and wrote $archive"
