#!/bin/sh
# Runs every automated check for Claude Buddy:
#   1. builds the app the way install.sh does, and checks the bundle
#   2. builds and runs tests/main.swift against the app's sources (rendering, settings, placement, windows, commands)
#   3. feeds sample events to the Claude Code hook with a throwaway HOME
set -e
cd "$(dirname "$0")/.."
OUT=$(mktemp -d "${TMPDIR:-/tmp}/claudebuddy-checks.XXXXXX")
trap 'rm -rf "$OUT"' EXIT
fail=0

echo "== Build"
./build.sh
plist="build/Claude Buddy.app/Contents/Info.plist"
[ "$(plutil -extract CFBundleIdentifier raw "$plist")" = "com.dianussuqlain.claudebuddy" ] || { echo "FAIL  bundle id"; fail=1; }
[ "$(plutil -extract CFBundleExecutable raw "$plist")" = "ClaudeBuddy" ] || { echo "FAIL  executable name"; fail=1; }
[ -x "build/Claude Buddy.app/Contents/MacOS/ClaudeBuddy" ] || { echo "FAIL  executable missing"; fail=1; }
[ "$(plutil -extract CFBundleIconFile raw "$plist")" = "AppIcon" ] || { echo "FAIL  CFBundleIconFile"; fail=1; }
[ -s "build/Claude Buddy.app/Contents/Resources/AppIcon.icns" ] || { echo "FAIL  icon missing"; fail=1; }
cmp -s assets/AppIcon.icns "build/Claude Buddy.app/Contents/Resources/AppIcon.icns" || { echo "FAIL  bundled icon"; fail=1; }
# The icon has all 10 sizes (16 to 1024 px), so a wrongly regenerated .icns is caught.
iconutil -c iconset -o "$OUT/AppIcon.iconset" "build/Claude Buddy.app/Contents/Resources/AppIcon.icns" 2>/dev/null || true
for sz in 16 32 128 256 512; do
  for f in "icon_${sz}x${sz}.png" "icon_${sz}x${sz}@2x.png"; do
    [ -s "$OUT/AppIcon.iconset/$f" ] || { echo "FAIL  icon size $f missing"; fail=1; }
  done
done
[ "$(plutil -extract LSMinimumSystemVersion raw "$plist")" = "13.0" ] || { echo "FAIL  minimum system not 13.0"; fail=1; }
for h in claudebar-hook.sh claudebar-statusline.sh; do
  cmp -s "hooks/$h" "build/Claude Buddy.app/Contents/Resources/hooks/$h" || { echo "FAIL  bundled $h"; fail=1; }
done
minos=$(vtool -show-build "build/Claude Buddy.app/Contents/MacOS/ClaudeBuddy" 2>/dev/null | awk '/minos/ { print $2; exit }')
[ "$minos" = "13.0" ] || { echo "FAIL  binary built for macOS '$minos', not 13.0"; fail=1; }
echo "ok    bundle: id, executable, icon (10 sizes), hooks, macOS 13"

echo "== Checks"
srcs=$(ls Sources/*.swift | grep -v '/main.swift$')
# shellcheck disable=SC2086
swiftc -O -target "$(uname -m)-apple-macos13" -o "$OUT/checks" $srcs tests/main.swift \
  -framework Cocoa -framework IOKit -framework ServiceManagement 2>&1 | grep -v -E 'deprecated|^[0-9 ]*\||^ *`-|^$' || true
"$OUT/checks" || fail=1

echo "== Hook"
home="$OUT/home"; mkdir -p "$home"
ev='{"session_id":"abc-123","transcript_path":"/tmp/t.jsonl","cwd":"/tmp","tool_name":"Bash"}'
printf '%s' "$ev" | HOME="$home" sh hooks/claudebar-hook.sh working
s=$(cat "$home/.claude/claudebar/sessions/abc-123" 2>/dev/null || true)
case "$s" in "working "*" Bash") echo "ok    working + tool recorded" ;; *) echo "FAIL  hook working: '$s'"; fail=1 ;; esac
printf '%s' "$ev" | HOME="$home" sh hooks/claudebar-hook.sh waiting
case "$(cat "$home/.claude/claudebar/sessions/abc-123")" in waiting*) echo "ok    waiting recorded" ;; *) echo "FAIL  hook waiting"; fail=1 ;; esac
[ "$(sed -n 2p "$home/.claude/claudebar/meta/abc-123")" = "/tmp" ] && echo "ok    meta written" || { echo "FAIL  hook meta"; fail=1; }
printf '%s' "$ev" | HOME="$home" sh hooks/claudebar-hook.sh end
[ ! -e "$home/.claude/claudebar/sessions/abc-123" ] && echo "ok    end removes the session" || { echo "FAIL  hook end"; fail=1; }
out=$(printf '%s' "$ev" | HOME="$home" sh hooks/claudebar-hook.sh working)
[ -z "$out" ] && echo "ok    hook prints nothing" || { echo "FAIL  hook printed output"; fail=1; }

echo
[ $fail = 0 ] && echo "ALL CHECKS PASSED" || echo "SOME CHECKS FAILED"
exit $fail
