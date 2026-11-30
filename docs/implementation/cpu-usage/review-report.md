# Review: lower CPU use (with spinner verbs)
2026-12-01 · ca8502d..working tree · 12 code files (spinner verbs `dda4fce`, 8 fps `43087ad`, and the uncommitted CPU fix)

Changed files:
- `Sources/ClaudeWords.swift` (new, spinner verbs): reads Claude Code's word lists, `spinnerVerbs`, done word, to-dos.
- `Sources/App.swift`: turn word, to-do and done line in `scene()`; frame rate as a pure function; visibility, lock,
  sleep and battery; `-sessionsDir` for measuring.
- `Sources/Details.swift`: `turn_duration` and `TodoWrite` from the transcript; first read limited to the end.
- `Sources/Mascot.swift`: `FrameKey` / `frameKey`; title column fitted to the words.
- `Sources/MenuBarMascot.swift`: screen colour space and BGRA; `MascotFrames` cache; layer updated only on change.
- `Sources/DesktopMascot.swift`: the same for the desktop mascot.
- `Sources/Power.swift` (new): on battery, and notice of changes; `-powerSource` for measuring.
- `build.sh`, `tests/run.sh`: link IOKit. `tests/main.swift`: new checks. `tests/cpu.sh` (new): measuring.

| # | Severity | Where | Finding | Status |
|---|---|---|---|---|
| 1 | Major | `Sources/Details.swift` `TranscriptReader.details` | Spinner verbs made `scene()` call `detailInfo()` (done line, to-dos on older Claude Code). That runs on every frame of every mascot, on the main thread, so a session's first transcript read (the whole file, from byte 0) now happens whenever a turn finishes, even with no panel open. A 100 MB transcript froze the mascots for seconds. Before, only the details views read it | Fixed: the first read starts 4 MB from the end, skipping the cut-off line (every value kept is a "latest" one). 2 checks added |
| 2 | Minor | `tests/main.swift` | The plan asked for a check that frames sharing a key look the same (the spec's "stale frame" risk); only indirect checks were there | Fixed: over 10 s of idle, frames with the same key differ by at most a soft edge (128 of 255; a missed 1-pixel move gives about 255) |
| 3 | Note | `Sources/Mascot.swift` `Pose` | A field added to `Pose` later but not to `frameKey` would freeze idle frames that only change it | Fixed: a comment on `Pose` says so |
| 4 | Note | `Sources/App.swift` | The new visibility block was inserted between `asleep`'s doc comment and `asleep` | Fixed: the comment is back on `asleep` |

**Verdict:** ready for testing. Re-tested after the fixes: `./tests/run.sh` 205 passed, 0 failed, hooks 5/5; live
launch ran 20 s with no crash report.

## Checklist
- Matches the spec and plan: ok. All five fixes and the checks are in. Additions, each with its reason:
  `-sessionsDir` and `-powerSource` launch arguments (measuring only: the app reads `~/.claude` from the user
  account, so `HOME` can't be used, and the battery state had to be pretended); `caffeinate` in `tests/cpu.sh` (with
  the display asleep the app rightly stops drawing, which made figures read low). One target just missed: menu bar
  only, idle, 1.1% against under 1% (a fixed floor, the same with one mascot or two).
- Correct on real inputs: ok. Empty session folder, idle and busy sessions, long transcripts (#1), no Claude Code
  installed (built-in words), unknown screen (sRGB), no battery (desktop Macs: `onBattery` false).
- Errors: ok. Nothing on these paths needs to be shown to the user; failures fall back (built-in words, sRGB,
  drawing every frame).
- Concurrency and lifetimes: ok. Everything is on the main thread except `ClaudeWords.load()`, which touches
  only its own locals and hands its result back on the main queue. The IOKit source is added to the main run loop.
  Observers live as long as the app delegate (the whole run), and their closures use `[weak self]`.
- Builds that differ: ok. One `-O` build; the checks, CPU figures and live launch used it.
- Secrets and privacy: ok. Nothing leaves the Mac. Claude Code's program is only read for its word lists; to-dos and
  transcripts are read as before. No tokens are touched.
- Untrusted input: ok. The extracted words are validated (letters only, 1–30 characters, at least 20), and
  `spinnerVerbs` and task files are parsed as data and only displayed.
- Tests: ok. Frame keys, the image cache, colour, frame rates, long transcripts, plus the spinner-verbs checks.
  Window visibility and battery changes need a person (hand-over).
- Performance: ok after #1. Idle 2.4 → 1.1%, busy on charger 5.7 → 3.2%, on battery 1.7%.
- Docs: the spec, plan, test and review reports are written. README, changelog and troubleshooting wait for
  workflow step 7.
- Fits in: ok. Same style: enums for pure helpers, `// MARK:`, short why-comments.
- Leftovers: ok. No probes or debug logging; the two launch arguments are documented where they're read.

## Built-in code review
`/code-review ca8502d` found 10 issues. It read whole files, so most are in code this change didn't touch:
- Transcript read on the main thread → **#1** (made worse by this change; fixed).
- The other 9 are older code, listed below and not changed.

## Seen nearby (not changed)
These are older than this change, each confirmed by reading the code. Fixing them is separate work.
- **Slash commands typed into the wrong app** (`App.swift` `hostApp`): a saved ancestor PID that was reused by
  another app after Terminal was force-quit passes `kill(pid, 0)`, so `/compact` could be typed into, say, Slack.
  Most serious of these; worth a fix soon.
- **"Needs you" can stick for hours** (`App.swift` `computeMood`): `waiting` has no staleness limit, unlike `working`
  (20 min) and `done` (60 s). Pressing Esc at a permission prompt sends no hook.
- **The hook's temp file is shared** (`hooks/claudebar-hook.sh`): parallel tool calls write the same `$f.tmp`, and the
  meta file is written in place, so a state file can be empty or half-written for a moment.
- **The Touch Bar doesn't come back after a screenshot** when "keep showing" is off and "pop up on changes" is on.
- **The minimum macOS is wrong:** Info.plist says 10.15, but the app uses macOS 11 APIs without checks. The approved
  Mac app spec raises it to 13 anyway.
- **Project skills:** the hook names them by folder, not by their `name:`, and doesn't skip `user-invocable: false`.
- **`./install.sh --uninstall`** fails when `~/.claude/settings.json` doesn't exist (noted in the last review too).
- **`CLAUDE_CONFIG_DIR`:** plan usage never shows, because the status line and the app look up the account differently.
- **Wording:** the Settings note says the menu bar icon "always stays", but "Only while Claude is running" hides it;
  a comment says tap "jumps to the app" where it only shows the bar.
