# Step 6: Tests and verification

The repo has no tests today. This adds a small, dependency-free check that the `test-feature` skill can run.

## Automated (`tests/run.sh`)

`tests/run.sh` compiles `Sources/*.swift` (except `main.swift`'s app start-up, moved behind a tiny `App.swift` entry point) together with `tests/Checks.swift` into a check program with `swiftc`, runs it, and exits non-zero on any failure.

| Check | How |
|---|---|
| Build | `./build.sh` succeeds with no warnings promoted to errors; the app bundle has the new name and bundle ID (`plutil`) |
| Renderer, every mood | Render `idle`, `working`, `waiting`, `done` at t = 0, 0.5, 2, 4 s into an off-screen `CGContext` at desktop size (120 × 90) and menu bar size (30 × 22). Assert: enough non-transparent pixels, the mascot's coral colour is present, nothing is drawn outside the bounds |
| Settings defaults | With `hasTouchBar` forced false: desktop + menu mascot on, Touch Bar off. Forced true: the reverse. Existing keys (`onlyWithClaude`, `runCommands`...) are read from their old names |
| Touch Bar detection | `Mac14,2` → false, `MacBookPro16,1` → true, `Mac14,7` → true |
| Position clamping | A saved origin off every screen is reset to bottom-right; a valid one is kept |
| Panel placement | Opens on the side with room (mascot at the left screen edge → panel to the right, and vice versa) |
| Command list filter | Filtering "comp" keeps `/compact`, drops `/clear` |
| Window flags | The desktop panel has the expected style mask, level and collection behaviour for both full-screen settings |
| Hooks still parse | Feed a sample hook JSON to `hooks/claudebar-hook.sh` with `HOME` set to a temp folder; the session file appears with the right state |

## Live check on this Mac (done by me before hand-over)

- Launch the built app (its new bundle ID gives it fresh preferences, so the defaults for this Mac are what you see). Confirm no crash and no Touch Bar calls in the log; one `NSLog` line at start says which modes are on.
- Use **Preview animation** for each mood and take a screenshot of the desktop mascot, the menu bar mascot and the pop-out panel (also used for the README).
- CPU: measure with `top -l` over 30 s while idle-animating. Target: under ~2% for the desktop + menu bar modes together; about 0.1% when asleep (as today).
- Check the window stays above a full-screen app and on every Space.

There is no iPhone involved (macOS app), so no device install step.

## Then

- `review-feature` skill, fix what it finds, `tests/run.sh` again.
- Hand-over: what to try (drag it, click it, hover, run a command from the pop-out, switch modes in Settings, start and quit Claude).
