# Test report: desktop-mascot (Claude Buddy)

**Re-run after the review fixes (2026-11-30 23:58):** `./tests/run.sh` → build PASS, **138 passed, 0 failed** (one check added), hook 5/5. The app was relaunched: it runs, CPU idle 3.4–4.2%. The first run is below.

2026-11-30 23:36 · 37edcd6 (worktree-desktop-mascot-spec) · uncommitted changes: yes (the whole implementation)

Detected stack: plain Swift / AppKit, built with `swiftc` by `build.sh` (no Xcode project, no package manager). No `docs/testing.md` yet. The checks are `tests/run.sh` plus a launch check on this Mac (MacBook Air M2, `Mac14,2`, macOS 27.2.1, no Touch Bar). Not an iOS app, so there is no iPhone step.

| # | Check | Command | Result | Detail |
|---|---|---|---|---|
| 1 | Release build + bundle | `./tests/run.sh` (Build) | PASS | `swiftc -O`, signed with the Apple Development certificate; bundle id `com.dianussuqlain.claudebuddy`, executable `ClaudeBuddy`. 2 compiler warnings, both the old `activateIgnoringOtherApps` deprecation already in the code (`Sources/App.swift:160`, `:782`) |
| 2 | Swift checks | `./tests/run.sh` (Checks) | PASS | **137 passed, 0 failed**: renderer for 4 moods × 4 times × 2 sizes (drawn, coral body visible, nothing outside its box), menu bar image, settings defaults with and without a Touch Bar, Touch Bar model list and override, old preference keys, change notification, per-display position save/reset, desktop and pop-out placement, desktop panel flags (non-activating, clear, all Spaces, full-screen level on/off), layout for every size, whole desktop view renders, command filter, detail and stats chips |
| 3 | Claude Code hook | `./tests/run.sh` (Hook) | PASS | 5/5: working + tool, waiting, meta file, end removes the session, prints nothing (throwaway `HOME`) |
| 4 | Launch on this Mac | `open "build/Claude Buddy.app"`, watched 20 s | PASS | Process running, desktop mascot window on screen (level 25, 230 × 108 pt, bottom-right), 0 crash reports in `~/Library/Logs/DiagnosticReports` |
| 5 | CPU (desktop + animated menu bar both on) | `top -l 5 -s 3 -pid …` | MEASURED | Idle ≈ 3.4–4.3 %, Claude busy ≈ 5.1–7.1 % (busy simulated with a temporary session file, removed afterwards). Above the plan's ~2 % target; was 18–22 % before the optimisation pass (see below). Asleep (no Claude running): timers stop, as before |

**Verdict:** all checks passed. CPU is higher than the plan's target (see check 5). The look and feel can only be judged by you in the live app: this session can't take screenshots (no Screen Recording permission).

## Not run
- **iPhone / device install:** not applicable (macOS app).
- **Screenshots and visual check:** `screencapture` failed with "could not create image from display" because this background session has no Screen Recording permission. Window positions and sizes were checked through `CGWindowListCopyWindowInfo` instead.
- **Touch Bar mode:** this Mac has no Touch Bar. The Touch Bar code is unchanged apart from being switched on and off. Its setting is greyed out here, which the checks confirm.
- **Typing a slash command into Claude:** needs Accessibility permission for the new bundle id, and a human at the keyboard.

## CPU notes (from `sample` profiles during the run)
- Swapping the menu bar icon's image each frame made macOS re-snapshot the status item for the other menu bars (`-[NSStatusItem _updateReplicants]`, about 16 ms each): **about 13 % CPU on its own at 10 fps.** The menu bar mascot is now a layer whose contents are swapped, and those copies are refreshed every 3 s.
- The desktop mascot is drawn into a layer's contents the same way. The status text is its own view, redrawn only when the text changes. The app runs at 8 fps while idle (15 fps before #13) and 30 fps while Claude is busy.
- What's left is mostly the fixed cost of committing two windows' layers each frame (`CA::Transaction::commit`).
