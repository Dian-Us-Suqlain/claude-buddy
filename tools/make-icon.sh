#!/bin/sh
# Makes assets/AppIcon.icns from the mascot (tools/make-icon/main.swift). Run only when the mascot or the icon's
# design changes; the .icns is committed, so building the app needs no extra step.
set -e
cd "$(dirname "$0")/.."
OUT=$(mktemp -d "${TMPDIR:-/tmp}/claudebuddy-icon.XXXXXX")
trap 'rm -rf "$OUT"' EXIT
srcs=$(ls Sources/*.swift | grep -v '/main.swift$')
# shellcheck disable=SC2086
swiftc -O -target "$(uname -m)-apple-macos13" -o "$OUT/make-icon" $srcs tools/make-icon/main.swift \
  -framework Cocoa -framework IOKit -framework ServiceManagement
"$OUT/make-icon" "$OUT/AppIcon.iconset"
mkdir -p assets
iconutil -c icns -o assets/AppIcon.icns "$OUT/AppIcon.iconset"
echo "Wrote assets/AppIcon.icns"
