#!/bin/sh
# Builds build/Claude Buddy.app (macOS 13 or later), with its icon and the Claude Code hook scripts it installs.
set -e
cd "$(dirname "$0")"
APP="build/Claude Buddy.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/hooks"
swiftc -O -target "$(uname -m)-apple-macos13" -o "$APP/Contents/MacOS/ClaudeBuddy" Sources/*.swift \
  -framework Cocoa -framework IOKit -framework ServiceManagement
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp hooks/claudebar-hook.sh hooks/claudebar-statusline.sh "$APP/Contents/Resources/hooks/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Claude Buddy</string>
  <key>CFBundleDisplayName</key><string>Claude Buddy</string>
  <key>CFBundleIdentifier</key><string>com.dianussuqlain.claudebuddy</string>
  <key>CFBundleExecutable</key><string>ClaudeBuddy</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
# Sign with a real identity when there is one (CLAUDEBUDDY_SIGN_ID, else the first "Apple Development"
# certificate), so macOS keeps the Accessibility permission (used to type slash commands) across
# rebuilds. Ad-hoc signing changes identity every build, and the permission would need granting again.
SIGN_ID="${CLAUDEBUDDY_SIGN_ID:-$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development[^"]*\)".*/\1/p' | head -1)}"
if [ -n "$SIGN_ID" ] && codesign --force --sign "$SIGN_ID" "$APP" >/dev/null 2>&1; then
  echo "Signed with $SIGN_ID"
else
  codesign --force --sign - "$APP" >/dev/null 2>&1 || true
fi
echo "Built $APP"
