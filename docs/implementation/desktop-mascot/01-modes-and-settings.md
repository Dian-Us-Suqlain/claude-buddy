# Step 1: Modes and Settings

## 1a. `Sources/Settings.swift` (new)

One place for every preference, backed by `UserDefaults`, posting a `Settings.changed` notification when anything changes.

| Key | Type | Default |
|---|---|---|
| `touchBarMode` | Bool | `Settings.hasTouchBar` |
| `desktopMode` | Bool | `!hasTouchBar` |
| `menuBarMascot` | Bool | `!hasTouchBar` |
| `desktopSize` | `small` / `medium` / `large` | `medium` (≈ 120 × 90 pt; small 0.75×, large 1.5×) |
| `desktopOrigin` | point (per screen, by display ID) | bottom-right of the main screen, above the Dock |
| `desktopOverFullScreen` | Bool | **true** (decision 3) |
| `showStateLabel` | Bool | true |
| `onlyWithClaude`, `runCommands`, `keepShowing`, `autoShow` | existing keys | unchanged |

Existing keys move here from `AppDelegate` with the same key names, so saved choices carry over.

**Touch Bar detection** (`Settings.hasTouchBar`): `hw.model` is in the list of Touch Bar MacBook Pros (2016–2022: `MacBookPro13,2`, `13,3`, `14,2`, `14,3`, `15,1`–`15,4`, `16,1`–`16,4`, `17,1`, `Mac14,7`). An override is available: `defaults write <bundle id> forceTouchBar -bool YES`. This Mac (`Mac14,2`) returns false.

## 1b. Touch Bar setup made optional (`main.swift`)

- Move the bar / Control Strip / tray creation out of `applicationDidFinishLaunching` into `enableTouchBar()` / `disableTouchBar()`.
- Call them when `touchBarMode` is on or off at launch, and live when it changes.
- When off: no `PrivateTouchBar` calls at all (no Control Strip presence, no modal bar).
- `sleep()` / `wake()` (the "Only while Claude is running" logic) call into every enabled mode instead of the Touch Bar only.
- Menu items "Show on Touch Bar" / "Hide from Touch Bar" / "Keep on Touch Bar" are shown only when the Touch Bar mode is on.

## 1c. One frame timer for every mode

Today `frame()` runs at 30 fps and redraws the Touch Bar views. It becomes:

```
model.tick()
if touchBar on   → redraw bar page + tray (as now)
if desktop shown → desktopView.needsDisplay = true
if menu mascot   → every 3rd frame (10 fps) re-render the status item image
if popout open   → redraw its current tab (Stats refresh stays at 15 s)
```

The timer only runs while at least one surface is visible, and stops in `sleep()` as now.

## 1d. Settings window (`Sources/SettingsWindow.swift`, new)

A small, ordinary, non-resizable window opened from the menu bar menu ("Settings…", ⌘,) and from the pop-out panel's gear button. Built in AppKit with stacked checkboxes and pop-ups, no storyboard.

```
Show the mascot
  [✓] On the desktop
        Size: [Medium ▾]   [✓] Show status text
        [✓] Float over full-screen apps            [Reset position]
  [✓] In the menu bar (animated)
  [ ] On the Touch Bar          (greyed out: "No Touch Bar on this Mac")

Behaviour
  [✓] Only while Claude is running
  [ ] Run slash commands right away
  [✓] Pop up when status changes        (Touch Bar only)
```

If all three modes are turned off, the menu bar icon stays (static) so the app can always be reached. The checkbox for the last mode left on shows a short note about this.
