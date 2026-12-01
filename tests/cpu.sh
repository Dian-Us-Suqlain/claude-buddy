#!/bin/sh
# Measures Claude Buddy's CPU use (run by hand; takes about 3 minutes, and depends on the Mac).
# Runs the built app 30 s per state, after 8 s to settle, with a made-up session folder (-sessionsDir),
# so "idle" and "busy" don't depend on what Claude Code is doing. Prints % of one CPU core.
#   tests/cpu.sh            build first
#   tests/cpu.sh --no-build use build/Claude Buddy.app as it is
set -e
cd "$(dirname "$0")/.."
[ "$1" = "--no-build" ] || ./build.sh >/dev/null
BIN="build/Claude Buddy.app/Contents/MacOS/ClaudeBuddy"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/claudebuddy-cpu.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
SECS=${CPU_SECS:-30}

cputime() { ps -o cputime= -p "$1" | awk -F'[:.]' '{ print $1 * 60 + $2 + ("0." $3) }'; }

# measure <label> <idle|busy> <desktop YES|NO> <ac|battery>   (the power source is pretended, -powerSource)
measure() {
  dir="$TMP/$1"; mkdir -p "$dir"
  now=$(date +%s)
  if [ "$2" = busy ]; then echo "working $now $now $now Bash" > "$dir/cpu-test"; else echo "idle $now $now $now" > "$dir/cpu-test"; fi
  "$BIN" -sessionsDir "$dir" -desktopMode "$3" -menuBarMascot YES -onlyWithClaude NO -skipSetup YES -powerSource "$4" >/dev/null 2>&1 &
  pid=$!
  sleep 8; a=$(cputime $pid)
  sleep "$SECS"; b=$(cputime $pid)
  kill $pid; wait $pid 2>/dev/null || true
  printf '%-38s %5.1f%%\n' "$1" "$(echo "($b - $a) / $SECS * 100" | bc -l)"
}

# Keep the display on while measuring: with it off, the app rightly stops drawing and every figure reads low.
caffeinate -du -w $$ &
if pgrep -x ClaudeBuddy >/dev/null; then echo "Note: another Claude Buddy is running; its CPU is not counted."; fi
measure "idle, desktop + menu bar"             idle YES ac
measure "busy, desktop + menu bar"             busy YES ac
measure "busy on battery, desktop + menu bar"  busy YES battery
measure "idle, menu bar only"                  idle NO  ac
measure "busy, menu bar only"                  busy NO  ac
