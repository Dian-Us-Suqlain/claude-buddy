#!/bin/sh
# Builds Claude Buddy, puts it in ~/Applications (Launchpad, Spotlight), connects it to Claude Code, and opens it.
#   ./install.sh            build + install + connect + open
#   ./install.sh --login    also start Claude Buddy when you log in (you can also turn this on in its Settings)
#   ./install.sh --uninstall
set -e
cd "$(dirname "$0")"
DEST="$HOME/Applications/Claude Buddy.app"
BIN="$DEST/Contents/MacOS/ClaudeBuddy"
OLD_AGENT="$HOME/Library/LaunchAgents/com.touchbarclaude.app.plist"
LEGACY_AGENT="$HOME/Library/LaunchAgents/com.dianussuqlain.claudebuddy.plist"

if [ "$1" = "--uninstall" ]; then
  pkill -x ClaudeBuddy 2>/dev/null || true
  # Use the installed app to undo what it did. An older install only has a copy in build/, which may predate
  # --disconnect (it would just start the app), so build it fresh first.
  if [ ! -x "$BIN" ]; then ./build.sh >/dev/null; BIN="build/Claude Buddy.app/Contents/MacOS/ClaudeBuddy"; fi
  "$BIN" --stop-at-login >/dev/null 2>&1 || true
  ok=1
  "$BIN" --disconnect || ok=0
  launchctl unload "$LEGACY_AGENT" 2>/dev/null || true
  rm -f "$LEGACY_AGENT"
  rm -rf "$DEST"
  if [ $ok = 1 ]; then echo "Claude Buddy removed."; else echo "Claude Buddy removed, but its hooks are still in ~/.claude/settings.json (see above)."; exit 1; fi
  exit 0
fi

./build.sh
pkill -x ClaudeBuddy 2>/dev/null || true
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto "build/Claude Buddy.app" "$DEST"
echo "Installed $DEST"

"$BIN" --connect
[ "$1" = "--login" ] && "$BIN" --start-at-login

[ -f "$OLD_AGENT" ] && echo "Note: the original Touchbar Claude is also set to start at login ($OLD_AGENT). Left as it is."
sleep 0.5
open "$DEST"
echo "Claude Buddy is open. It shows up while Claude is running; open it again from Launchpad or Spotlight for Settings."
