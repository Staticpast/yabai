#!/bin/bash
#
# Build an optimised binary in bin/ and sign it.
#
# The default identity is the Developer ID Application certificate in the keychain.
# A stable identity lets macOS keep the Accessibility permission between builds.
#
#   YABAI_SIGN_IDENTITY   certificate name or SHA-1 hash

set -euo pipefail

cd "$(dirname "$0")/.."

make -j1 install
codesign --force --timestamp --options runtime --sign "${YABAI_SIGN_IDENTITY:-Developer ID Application}" bin/yabai
codesign --verify --strict bin/yabai
