#!/bin/bash
#
# Print the Homebrew cask for a release.
#
# Usage: write-cask.sh <tag> <path of the released app archive>

set -euo pipefail

tag="$1"
archive="$2"

cat <<CASK
# \`scripts/write-cask.sh\` in Staticpast/yabai writes this file at each release.
cask "yabai" do
  version "${tag#v}"
  sha256 "$(shasum -a 256 "$archive" | cut -d ' ' -f 1)"

  url "https://github.com/Staticpast/yabai/releases/download/v#{version}/$(basename "$archive")"
  name "Yabai by Staticpast"
  desc "Tiling window manager, unofficial Staticpast build"
  homepage "https://github.com/Staticpast/yabai"

  depends_on arch: :arm64
  depends_on macos: :golden_gate

  app "yabai.app"
  binary "#{appdir}/yabai.app/Contents/MacOS/yabai"
  manpage "#{appdir}/yabai.app/Contents/Resources/yabai.1"

  caveats <<~EOS
    Start Yabai now and at each login:
      yabai --start-service

    Then allow Yabai by Staticpast in System Settings > Privacy & Security > Accessibility.

    After an upgrade, start the new version:
      yabai --restart-service

    Before you uninstall, remove the service:
      yabai --stop-service
      yabai --uninstall-service
  EOS
end
CASK
