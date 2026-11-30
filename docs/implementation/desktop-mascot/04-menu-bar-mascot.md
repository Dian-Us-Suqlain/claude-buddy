# Step 4: Animated menu bar mascot

## `Sources/MenuBarMascot.swift` (new)

- Renders `Renderer.draw(..., compact: true)` into an `NSImage` about **30 × 22 pt** at the screen's scale (Retina), and sets it as `statusItem.button?.image`.
- **Not a template image**: the mascot keeps its colours, as on the Touch Bar. It sits on a transparent background, so it reads on light and dark menu bars. Check both.
- Updated at **10 fps** (every 3rd frame of the shared 30 fps timer), which is enough for a 22 pt sprite and keeps CPU low. While idle with no motion it could drop to 5 fps; decided after measuring.
- When the menu bar mascot setting is off, the status item goes back to the existing static `menuIcon()`.

## Clicks on the status item

| Click | Result |
|---|---|
| Left click | Opens the pop-out panel (step 3) under the icon when the desktop mascot is **off**. When the desktop mascot is on, opens the existing menu as today |
| Right-click, or ⌥-click | Always opens the menu (Settings…, mode toggles, Preview animation, Quit) |

So the menu bar mascot works on its own as a full replacement for the Touch Bar: glance, click for details, commands and stats.

## Menu changes (`setupMenuBar` in `main.swift`)

```
● Status line (unchanged)
─────────
Show desktop mascot            ✓
Animate menu bar mascot        ✓
Show on Touch Bar              (only when that mode is on)
Reset desktop mascot position
─────────
Preview animation ▸
Settings…                      ⌘,
─────────
Quit Claude Buddy              ⌘Q
```

The remaining toggles (Only while Claude is running, Run slash commands right away, Pop up when status changes) move into Settings, so the menu stays short.
