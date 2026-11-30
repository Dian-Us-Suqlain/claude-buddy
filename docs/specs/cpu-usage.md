# Spec: Claude Buddy uses too much CPU

Status: **waiting for approval** (2026-12-01)

## Symptom

With the desktop mascot and the animated menu bar mascot both on, Claude Buddy uses about **6.5–8% of one CPU core** all the time, idle or busy. On an 8-core M2 that is about 1% of the Mac, but it never stops, and on an older Intel Mac it would be roughly 2–3× more and would drain the battery. A menu bar helper should cost close to nothing while idle. The desktop-mascot plan's target was under 2%.

## Evidence

Measured on this M2 (8 GB), `ps` CPU time over 30 s after an 8 s settle, both mascots on, built from `main` + the 8 fps change:

| State | Frame rate | CPU (one core) |
|---|---|---|
| Idle (no session working) | 15 fps | 7.2% |
| Idle | 8 fps | 6.5% |
| Busy | 30 fps | about 7.8% |

The review on 2026-11-30 measured about 3.5–4% idle, before spinner verbs. Halving the idle frame rate saved only 0.7%, so most of the cost does not scale with frames as expected.

A 10 s `sample` of the idle app shows the main thread's work, per frame:
- **Drawing a new desktop mascot image** (`DesktopMascotView.frameTick` → `Renderer.draw`): the largest part.
- **Drawing a new menu bar image** (`MenuBarMascot.cgImage`): about half that.
- **Colour conversion** (`vImage` premultiply, lookup tables, `AnyToAny`, `CGSColorMaskCopyARGB8888`): the images are drawn in one colour space (sRGB for the menu bar) and converted to the display's on every frame, each time.
- **Status polling** (`StatusModel.tick` → `readSessions`, `activeTodo`, `Limits.read`): already limited to every 0.4–1 s, a smaller share.

Not yet known: how much is spent outside the app (WindowServer compositing the two layers), which `ps` does not show. The fixes below are measured one at a time, so each one's effect is known.

## Proposed fixes (in order of expected effect)

1. **Don't redraw when nothing changed.** Idle breathing and blinking change the picture only a few times a second. Keep the last frame's image and its scene, and skip the draw and the layer update when the new scene would look the same (the same pixel offsets and eye state). Expected: most idle frames do no drawing at all.
2. **Draw in the display's colour space.** Create the bitmaps in the screen's colour space (as `NSScreen.colorSpace` gives), so the layer can use them as they are, with no conversion per frame.
3. **Stop drawing when nobody can see it:** screen locked or asleep, display off, the desktop mascot covered by a full-screen app (`occlusionState`), or the menu bar hidden. The status polling carries on, so the mascot is right when it reappears.
4. **Busy at 20 fps** for the desktop and menu bar mascots (the Touch Bar stays at 30). Small motions at this size look the same.
5. **On battery**, use the idle rate even while Claude works (an option, on by default).

Not proposed: cutting the polling further (it is already limited and small), or a different drawing engine (Metal or SwiftUI; too big a change for the gain).

## Target and how it will be checked

- Idle, both mascots on: **under 1.5%** of one core. Busy: under 4%. Default setup (menu bar mascot only), idle: under 1%.
- A repeatable script (`tests/cpu.sh`) runs the built app for 30 s in each state and prints the figures. It is run by hand and noted in the test report, not part of `tests/run.sh` (it takes minutes and depends on the Mac).
- New checks in `tests/main.swift`: an unchanged scene does no redraw, and bitmaps use the screen's colour space.
- Look: side-by-side check that the idle animation still looks smooth and the colours are unchanged.

## Risks

- Skipping redraws could leave a stale frame if a change is missed (a mood change, a status text change). The comparison will use the full scene, not a hand-picked subset.
- Occlusion reports can be late or wrong on some setups (Stage Manager, several Spaces). If it is unreliable, item 3 only uses lock and sleep.

## Open questions

- Should item 5 (battery) be a visible setting, or always on?
