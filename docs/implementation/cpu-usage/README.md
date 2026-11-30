# Plan: lower Claude Buddy's CPU use

Spec: [`docs/specs/cpu-usage.md`](../../specs/cpu-usage.md) (approved 2026-12-01; battery saving always on).
Status: **approved** (2026-12-01).

Target: idle with both mascots under 1.5% of one core, busy under 4%, menu bar mascot only and idle under 1%.
Each step is measured on its own (with `tests/cpu.sh`, step 6), so the report shows what each one saved.

## Step 1: skip frames that look the same

Every pose value is a continuous number, so no two frames are exactly equal. What matters is whether the
*drawn* picture would differ.

- `Sources/Mascot.swift`: split `drawStage` into "work out what to draw" and "draw it".
  - New `Renderer.frameKey(_ scene: Scene, compact: Bool, pixelsPerUnit: CGFloat) -> FrameKey` (Hashable).
    It holds the mood, the pose with every number rounded to half a device pixel, the stomp sprite frame,
    and the phase of each prop (bubble, sparks, confetti, flag, wall) rounded the same way.
  - `pixelsPerUnit` comes from the bitmap's size: the menu bar mascot is about 0.4 px per unit, so most of
    the idle breathing rounds to the same key; the desktop mascot is bigger and changes more often.
- `Sources/MenuBarMascot.swift`: `cgImage` keeps the last key and image per size and scale, and returns the
  same `CGImage` when the key has not changed.
- `MenuBarAnimator.show` and `DesktopMascotView.frameTick` (`Sources/DesktopMascot.swift`): set
  `layer.contents` only when the image object changed, and set the layer's frame and scale only when they
  changed. The status pill already updates only on a text change.

## Step 2: draw in the screen's colour space and pixel order

- `MenuBarMascot.cgImage` gains a `space: CGColorSpace` parameter. Callers pass their window's
  `screen?.colorSpace?.cgColorSpace` (sRGB if unknown), and the bitmap uses
  `premultipliedFirst | byteOrder32Little` (BGRA, the screen's own order) instead of RGBA.
- The clay, eye and prop colours stay defined in sRGB; Core Graphics matches them once while drawing,
  rather than the window server converting the whole image every frame.
- A cache entry from step 1 is dropped when the screen (and so the colour space) changes.

## Step 3: stop drawing when nobody can see it

In `Sources/App.swift` (`AppDelegate`), a new `visible` state, false when:
- the screens sleep (`NSWorkspace.screensDidSleepNotification` / `screensDidWakeNotification`),
- the session is locked or switched away (`com.apple.screenIsLocked` / `screenIsUnlocked` distributed
  notifications, `NSWorkspace.sessionDidResignActive` / `sessionDidBecomeActive`).

Per mascot:
- Desktop mascot: skip `frameTick` while its window is fully covered
  (`NSWindow.didChangeOcclusionStateNotification`, `occlusionState.contains(.visible)`).
- Menu bar mascot: skip while the status item's window is not visible (menu bar auto-hidden in full screen).

When nothing is visible anywhere, the timer drops to the 0.5 s "status only" rate, so the mood and the
words are still current when the mascot comes back. If occlusion turns out unreliable in testing (Stage
Manager, several Spaces), step 3 keeps only the sleep and lock part, as the spec allows.

## Step 4: 20 fps while busy

`startAnimating`: Touch Bar on → 30 fps as now; otherwise busy → 20 fps, idle → 8 fps.
The menu bar mascot draws every 2nd frame at 20 fps (10 fps) and every frame at 8 fps.

## Step 5: battery

- New `Power.onBattery` (`Sources/Settings.swift` or a small `Sources/Power.swift`), from IOKit's
  `IOPSGetProvidingPowerSourceType`, updated by `IOPSNotificationCreateRunLoopSource` so a plug or unplug
  re-runs `startAnimating`.
- On battery, the desktop and menu bar mascots use the idle rate (8 fps) even while Claude works. The Touch
  Bar keeps 30 fps (its animation is the point of it, and it has its own display). No setting.
- `build.sh` and `tests/run.sh` link `-framework IOKit`.

## Step 6: tests and measuring

- `tests/main.swift`, new checks:
  - the same scene twice gives the same key and the same image object; a mood change, a blink and a pose
    change of a pixel or more give a new key;
  - at menu bar size, the idle animation over 10 s produces far fewer distinct images than frames;
  - a bitmap made with a Display P3 space and BGRA order, read back, gives the same clay colour as before
    (within a small tolerance);
  - `startAnimating`'s rate choice (moved into a pure function): Touch Bar 30, busy 20, idle 8,
    on battery 8, nothing visible 0.5.
- `tests/cpu.sh` (new, run by hand): builds, then runs the app for 30 s per state and prints CPU per state:
  idle and busy, both mascots, and menu bar only. It uses a temporary session folder only if the app is told
  to (a hidden `-sessionsDir` launch argument, for measuring; the app reads `~/.claude` from the user
  account, so `HOME` cannot be used). Without it, "busy" is real Claude Code activity.
- Figures before and after each step go into `docs/implementation/cpu-usage/test-report.md`.

## Files

| File | Change |
|---|---|
| `Sources/Mascot.swift` | `FrameKey`, `frameKey(...)`, `drawStage` split |
| `Sources/MenuBarMascot.swift` | image cache, colour space and pixel order |
| `Sources/DesktopMascot.swift` | update the layer only on a new image; occlusion |
| `Sources/App.swift` | visibility, frame rate choice, battery |
| `Sources/Power.swift` | **new**: on battery or not |
| `Sources/Details.swift` or `App.swift` | hidden `-sessionsDir` for measuring |
| `build.sh`, `tests/run.sh` | link IOKit |
| `tests/main.swift`, `tests/cpu.sh` | checks, measuring script |

## Verification

1. `./tests/run.sh`: all checks pass.
2. `tests/cpu.sh` before and after; targets met, or the report says which one is not and why.
3. Then the `test-feature` and `review-feature` skills, as the workflow asks. These cover spinner verbs too,
   which was pushed before its own test and review.
4. You: watch the mascots for a minute idle and while Claude works; lock the screen and unlock it; unplug
   the charger while Claude works (the animation should slow to the idle rate, not stop).
