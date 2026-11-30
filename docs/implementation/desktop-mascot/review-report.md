# Review: desktop-mascot (Claude Buddy)
2026-11-30 · 37edcd6..working tree · 16 files (5 new Swift files, `main.swift` → `App.swift` + a new 8-line `main.swift`, `tests/`, `build.sh`, `install.sh`, small renames in `Details.swift`, `Presence.swift`, `Stats.swift`)

| # | Severity | Where | Finding | Status |
|---|---|---|---|---|
| 1 | Major | `Sources/App.swift` `send(_:fromPanel:)` | Commands sent from the pop-out panel gave no feedback when the desktop mascot was off (the default menu-bar-only case) or its status text was hidden. "Couldn't bring X to the front" was silent too | Fixed: a small toast window next to the desktop mascot, or under the menu bar icon |
| 2 | Major | `install.sh --uninstall` | Uninstalling Claude Buddy deleted the hooks and `~/.claude/claudebar`, which the original Touchbar Claude also uses | Fixed: they are kept while Touchbar Claude is installed or running, and only Claude Buddy's login item and process are removed |
| 3 | Major | `Sources/App.swift` `moodChanged` | A session asking for permission pulled the panel from Commands to Details mid-search | Fixed: only the Stats tab or a hover peek switches to Details |
| 4 | Minor | `Sources/PopoutPanel.swift` | Escape did nothing while the search field had focus (the field keeps Escape) | Fixed: Escape clears the search, then closes the panel |
| 5 | Minor | `Sources/DesktopMascot.swift` `tick` | A fast drag could start before the window took the mouse, so the drag was lost | Fixed: the window keeps the mouse while the button is down |
| 6 | Minor | `Sources/DesktopMascot.swift` | A quick click on the mascot could fall through to the app behind for up to one frame (66 ms when idle) | Fixed: mouse moves are watched while the mascot is shown (a global monitor, removed on hide) |
| 7 | Minor | `Sources/PopoutPanel.swift` | A hover peek closed while you typed in its search field | Fixed: the panel pins when it takes the keyboard |
| 8 | Minor | `Sources/PopoutPanel.swift` | The Accessibility hint closed as soon as you clicked the system permission prompt | Fixed by #1: the panel closes first and the hint is a toast for 6 s |
| 9 | Minor | `Sources/App.swift` `statusClicked` | Opening the menu left a pinned panel on screen over it | Fixed |
| 10 | Minor | `Sources/Settings.swift` | Reset position kept the last display, so with two screens the mascot did not come back to the main one | Fixed (check added) |
| 11 | Note | `Sources/PopoutPanel.swift` | Stats said "AS OF 120m ago" where the Touch Bar says "2h ago" | Fixed: reuses `StatsRenderer.ago` (check added) |
| 12 | Note | `Sources/PopoutPanel.swift` | The panel's own toast became unused after #1 | Removed |
| 13 | Major | Performance (plan step 6 target) | CPU is about 3.5–4% idle and about 6% while Claude works, with the desktop and animated menu bar mascots both on. The plan's target was under about 2%. Profiled down from 18–22%; what remains is the fixed cost of two windows updating each frame | **Decided 2026-12-01: idle lowered to 8 fps.** Measured with spinner verbs in (both mascots, idle, 30 s): 7.2% at 15 fps → 6.5% at 8 fps. The frame rate is not the main cost; see `docs/specs/cpu-usage.md` |

**Verdict:** ready for testing after the fixes above. The tests were re-run after them: 138 checks + 5 hook checks pass. One open decision remains (#13).

### #13: your call
Options, cheapest first:
- **Accept it** (about 4% / 6%). The Touch Bar version ran its mascot at 30 fps too.
- **Lower the idle frame rate** to about 8 fps (the idle motion is a slow breathe and blink). Likely about 2.5% idle.
- **A "Light animation" setting** that runs at 10 fps everywhere.

## Checklist
- Matches the spec and plan: ok, with these changes, each with its reason:
  - The panel is 400 × 200 (planned about 360 × 150), so the chips fit without clipping.
  - Details and Stats are drawn by a new `ChipFlow` rather than by adding a wrap mode to the Touch Bar renderers. This keeps Touch Bar output identical, since it can't be tested on this Mac.
  - Command results show in a toast, not in the status pill.
  - Both mascots are drawn as layer images, not view redraws (performance, #13).
  - README, CHANGELOG, LICENSE and the website are deferred to workflow step 7 ("finish the docs").
  - The paused "separate app" mode is not built, as decided.
- Correct on real inputs: ok. Empty command list and no session both give empty states. A saved position off every screen goes back to the corner. First run uses this Mac's defaults. Upgrade: a new bundle ID means fresh preferences, by design (plan step 5); hook data is unchanged.
- Errors: #1, #8.
- Concurrency and lifetimes: ok. Everything runs on the main thread. The timer is invalidated on sleep and recreated when the mood changes the frame rate. The global monitors are removed on close or hide. Closures use `[weak self]`.
- Builds that differ: ok. There is a single `-O` build, and the checks and live run used the same `build.sh` output.
- Secrets and privacy: ok. Nothing leaves the machine. The global mouse monitors read only the pointer position and button presses, never keys, and need no permission.
- Untrusted input: ok. The search text only filters. Typed commands are the catalog's sanitised names, as before.
- Tests: ok. 138 checks (rendering, settings, placement, window flags, layout, chips, filter, ago) plus hook checks. Window behaviour that needs a person (drag, hover, full-screen) is in your live test.
- Performance: #13.
- Docs: deferred to step 7 (see above). Comments explain why (for example the replicant cost, and why the hooks are kept on uninstall).
- Fits in: ok. Same style as the existing files: enums for pure helpers, `// MARK:` sections, short why-comments.
- Leftovers: ok. The one `NSLog` at start-up is planned (it says which modes are on). The CPU-test session file was removed after measuring.

## Built-in code review
`/code-review` on the same scope found 7 issues, all confirmed by reading the code paths:
- No feedback from panel sends → #1.
- Uninstall breaks Touchbar Claude → #2.
- The tab jumps while typing → #3.
- The menu opens over the panel → #9.
- A quick click falls through → #6.
- Reset keeps the display → #10.
- The permission hint disappears → #8.

All fixed. The checklist pass found #4, #5, #7 and #11.

## Seen nearby (not changed)
- `install.sh --uninstall` fails with a Python error if `~/.claude/settings.json` doesn't exist (`json.load` on a missing file). This was already the case before this change.
- `activateIgnoringOtherApps` is deprecated since macOS 14 (`App.swift`, two places). That code was already there and still works.

## After hand-over (2026-11-30)
- **The click-through setting was removed** at your request: it was too easy to switch on and hard to find the way back. This change only deletes code: the setting, its Settings checkbox and note, and its two checks in `DesktopMascot`. The clear margins of the window still let clicks through. Re-checked: `./tests/run.sh` gives 138 passed, 0 failed; hook 5/5; the app relaunched and runs.
