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

echo "== Checks"
srcs=$(ls Sources/*.swift | grep -v '/main.swift$')
# shellcheck disable=SC2086
swiftc -O -o "$OUT/checks" $srcs tests/main.swift -framework Cocoa -framework IOKit 2>&1 | grep -v -E 'deprecated|^[0-9 ]*\||^ *`-|^$' || true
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
