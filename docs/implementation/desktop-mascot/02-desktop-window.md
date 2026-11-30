# Step 2: The floating desktop mascot

## Window (`Sources/DesktopMascot.swift`, new)

`DesktopMascotPanel: NSPanel`

- `styleMask: [.borderless, .nonactivatingPanel]`: never takes focus from the terminal.
- `isOpaque = false`, `backgroundColor = .clear`, `hasShadow = false`.
- `isFloatingPanel = true`, `hidesOnDeactivate = false`, `becomesKeyOnlyIfNeeded = true`.
- Level: `.floating`, or `.statusBar` when "Float over full-screen apps" is on (needed to draw above full-screen windows).
- `collectionBehavior`: `[.canJoinAllSpaces, .stationary, .ignoresCycle]`, plus `.fullScreenAuxiliary` when floating over full-screen apps.
- Size from the setting. The window is taller than the resting mascot so the Done celebration (raised hand, confetti) is not clipped: the renderer already zooms out for it, so the window keeps a fixed size.
- Fades in and out (0.2 s) on show and hide, including when Claude starts or quits.

## View: `DesktopMascotView: NSView`

- Layer-backed, flipped, clear background. `draw(_:)` calls the existing `Renderer.draw(c, bounds:, scene: model.scene(), compact: true)` for the mascot.
- When "Show status text" is on, the state title and subtitle are drawn under the mascot in a small rounded pill (white text on a dark translucent pill, so it reads on any wallpaper). They come from the same `Scene.title` / `subtitle`. The window grows by the pill's height.
- **Hit-testing:** clicks count only on the mascot's body and pill. Clicks on the transparent margins pass through to the window below. Done by toggling `ignoresMouseEvents` from a cheap mouse-location check in the frame timer, the usual trick for shaped click-through windows.

## Mouse

| Action | Result |
|---|---|
| Click | Jump to the Claude session (`model.activateFocusApp()`, same as a Touch Bar tap) |
| Drag | Move the window; save the position on mouse up. Dragging never counts as a click (3 pt threshold) |
| Right-click, or click the small ⋯ that appears on hover | Open the pop-out panel (step 3) |
| Hover for 0.6 s | Open the pop-out panel on its **Details** tab; it closes when the mouse leaves both |

## Position

- Saved per display. If that display is gone, or the saved point is off-screen (resolution changed), reset to bottom-right of the main screen.
- Reacts to `NSApplication.didChangeScreenParametersNotification`.
- "Reset position" in Settings and in the menu.

## "Needs you"

When the mood turns to `waiting`, the mascot does a small hop (an offset applied to the view; the renderer itself is untouched) so it catches the eye. The Touch Bar already jumps to the Status page in this case; the desktop mascot needs its own signal.
