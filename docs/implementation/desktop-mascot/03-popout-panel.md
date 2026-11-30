# Step 3: Pop-out panel (Details, Commands, Stats)

Decision 4: a small panel that pops out next to the mascot, styled like the Touch Bar pages (dark rounded background, the same chips and gauges).

## Window (`Sources/PopoutPanel.swift`, new)

- `NSPanel`, borderless + non-activating, dark rounded `NSVisualEffectView` (`.hudWindow` material), about **360 × 150 pt**.
- Opens beside the desktop mascot, on whichever side has room. When opened from the menu bar mascot, it opens under the status item.
- Closes on Escape, a click outside it, or when its mascot hides.
- A **tab row** at the top: `Status` · `/` · `📊` (the same three icons as the Touch Bar switcher) and a gear (Settings).

## Tabs

| Tab | Content | Reused code |
|---|---|---|
| **Details** (mascot icon) | Model and effort, context used / limit, 5-hour and weekly usage, project and branch | `model.detailInfo()` + `DetailsRenderer.draw`, laid out on two lines instead of one |
| **/ Commands** | Scrollable, wrapping list of every slash command, the same colours (white built-in, gold project, coral yours, blue plugins). A search field at the top filters as you type. | `CommandCatalog.load` and the existing `send(_:)` |
| **📊 Stats** | 5 HOURS / WEEK gauges with reset times, CONTEXT, TOKENS TODAY, PROMPTS, SESSIONS, and AS OF when stale | `AccountUsage`, `TodayStats`, `StatsRenderer` |

The renderers draw one 30 pt row for the Touch Bar. In the panel they are drawn at 1× scale into wrapped rows, so their layout functions get a "wrap at width" path. Touch Bar output stays identical.

## Sending a command from the panel

`send(_:)` already brings the app running Claude to the front, waits until it really is in front, then types. Changes:

- It reports its result ("Typed /compact in Terminal…") through a `toast` on whichever surface asked: the Touch Bar commands page or the pop-out panel.
- The panel closes just before the target app is activated, so it never covers the terminal.
- Accessibility permission: same prompt and message, with the new app's name.

## When Claude needs you

If the mood turns to `waiting` while the panel is open on another tab, it switches to Details, matching the Touch Bar's jump back to Status.
