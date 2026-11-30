# Spec: Desktop mascot (for Macs without a Touch Bar)

Status: **decisions made (2026-11-30), see section 0**
Date: 2026-11-30

## 0. Decisions (from review on 2026-11-30)

1. **All three ways of showing the mascot**, chosen in a Settings window: the Touch Bar (as today), a **floating desktop mascot**, and an **animated menu bar mascot**. They can be combined. The app is named **Claude Buddy**.
   - **Paused (later, its own spec):** a "separate app" mode, meaning a Claude Code session working *behind external apps*. For example, asking Claude to pull information out of the web page you are looking at, via the Claude in Chrome extension or a script it writes to work out what to extract and how. Not part of this build.
2. **Size:** about 120 × 90 pt, bottom-right, for now. Small, Medium and Large are still offered, and the size may grow later.
3. **Full-screen apps:** the desktop mascot **does** float over them.
4. **Commands and Stats:** a **small pop-out panel** next to the mascot, styled like the Touch Bar pages. Not a right-click menu.
5. **Repo:** built for you as a **new public GitHub repo** anyone can clone. The MIT licence notice of the code it builds on stays in `LICENSE`.
6. **Folders:** everything stays in this project folder. Specs go in `docs/specs/` and plans in `docs/implementation/`.

Sections 4 and 5 below are the original draft. Where they differ from these decisions, the decisions win.

## 1. The problem

The open-source Touchbar Claude project shows a small animated Claude mascot on the MacBook Touch Bar. The mascot reflects what Claude Code is doing (Ready, Building, Needs you, Done), opens the Claude session when you tap it, and shows details when you hold it. Two more pages offer slash commands and plan usage.

Apple stopped putting Touch Bars in MacBooks after 2022. This MacBook Air M2 (`Mac14,2`) has none, so none of this is visible. What we want instead: **the same mascot living in a small floating window on the desktop**, always on top, showing the same states.

## 2. What the project already gives us

I read the code. The important finding is that **most of it does not depend on the Touch Bar at all**:

| Part | File | Tied to the Touch Bar? |
|---|---|---|
| Session state from Claude Code hooks (`~/.claude/claudebar/sessions`) | `hooks/claudebar-hook.sh`, `StatusModel` in `main.swift` | No |
| Plan usage and context from the status line | `hooks/claudebar-statusline.sh`, `Details.swift`, `Stats.swift` | No |
| Noticing when Claude starts and quits | `Presence.swift` | No |
| **Mascot drawing and animations** | `Mascot.swift` (`Renderer.draw(_ c: CGContext, bounds:, scene:, compact:)`) | **No.** It is drawn in code into any `CGContext`, scaled to the height it is given. |
| Slash command list and typing a command into Claude | `Commands.swift` | List: no. The page view is a Touch Bar scroller. |
| `MascotView` (tap and hold gestures) | `main.swift` | Partly. Gestures are set to `.direct` touches (Touch Bar only), and its size is fixed at 30 pt high. |
| Bar, pages, Control Strip, system tray item | `main.swift` (`PrivateTouchBar`, `NSTouchBar`) | Yes |
| Menu bar icon and menu | `main.swift` | No |

So the mascot, its states and all the data behind it can be reused as they are. The new work is a **window to host them** and **mouse input** in place of touch.

On this Mac, the private `DFRFoundation` framework is present and the app uses `dlsym` with guards, so the Touch Bar code should simply do nothing here instead of crashing. I have not run it yet; the plan will include checking that.

## 3. How others do it

Desktop pets for Claude Code are an established idea. Examples:

- **Hopet** (Swift, macOS 14+): a floating pet that mirrors Claude Code and Codex session state with animations and speech bubbles, using a floating `NSPanel` that never takes focus. https://github.com/BinaryFroggy/Hopet
- **OpenPets** (Swift, MIT): a native pet with a menu bar app, which several tools can update. https://github.com/alterhq/openpets
- **agent-paperclip** (Electron, MIT): reads a status file written by Claude Code hooks, which is the same design as ours. https://github.com/fredruss/agent-paperclip
- **tokiepet** (Python, Cocoa): a click-through overlay pet. https://pypi.org/project/tokiepet/

The usual macOS recipe for this kind of window (Apple Developer Forums and common samples):

- A **borderless `NSPanel`** with style `.nonactivatingPanel`, so clicking it never steals focus from your terminal.
- A **clear background** (`isOpaque = false`, `backgroundColor = .clear`, `hasShadow = false`), so only the mascot shows.
- **Level `.floating`** (above normal windows). `.statusBar` or higher also covers full-screen apps but feels intrusive.
- **`collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]`**, so it stays put when you switch desktops.
- **`ignoresMouseEvents`** for click-through when wanted.
- Note from the forums: borderless non-activating panels sometimes show a faint 1 px border, and click-through on a transparent window has had quirks since Sonoma, so both need checking on macOS 27.

Our case is easier than most of those projects: there are no sprite sheets to make, because the mascot is already drawn in code and scales cleanly.

## 4. Options

### A. Add a desktop mode to the existing app (recommended)

The same app, with a new `DesktopMascotWindow` that hosts the existing renderer. On a Mac with no Touch Bar it starts in desktop mode automatically. On a Touch Bar Mac you could turn it on too.

- **Pros:** reuses all the data, presence, details and command code; one install; the hooks and `install.sh` stay the same; upstream Touch Bar users get it too.
- **Cons:** `main.swift` (762 lines) gets a little more branching. Moderate change in a shared file.

### B. A separate small app (`Desktop Claude.app`) that shares the source files

- **Pros:** clean separation; the Touch Bar app stays untouched.
- **Cons:** two apps reading the same files, two menu bar icons if both run, and the build script and installer need doubling. More upkeep for little gain.

### C. Menu bar only (animated mascot in the menu bar icon)

- **Pros:** smallest; no floating window to manage.
- **Cons:** the menu bar is about 22 pt high, so the mascot is tiny and the animations are hard to read. Not what was asked. It could be a later extra.

**Recommendation: A.**

## 5. Proposed behaviour (first version)

**The window**
- A small transparent floating window with just the mascot. Default about **120 × 90 pt** (the mascot drawn at roughly 3 times its Touch Bar size), in the bottom-right corner above the Dock.
- Always on top of normal windows, on every desktop (Space). It does not take focus when clicked.
- **Drag** it anywhere; its position is remembered.
- **Size:** Small, Medium or Large from the menu bar menu.

**States** (same as the Touch Bar): Ready, Building (hammering), Needs you, Done (celebration). A short label under or beside the mascot shows the state text the Touch Bar shows (for example "Needs you · Claude is asking for permission"). It can be hidden.

**Mouse input** in place of touch:
- **Click:** jump to the Claude session (same as a tap today).
- **Hover or right-click:** a small panel with the details the long press shows (model, context, 5-hour and weekly usage, project and branch).
- **Right-click menu:** a **Slash commands** submenu (the same list as the `/` page, same colours where a menu allows) and a **Stats** item. This replaces the Touch Bar's three pages without needing extra windows.

**Comes and goes with Claude:** follows the existing **Only while Claude is running** setting. It appears when Claude starts and fades out a few seconds after it quits.

**Menu bar menu additions:** Show desktop mascot (on/off), Size, Click-through (the mascot ignores the mouse, so it never gets in the way), Reset position.

**Out of scope for the first version:** walking around the screen, sitting on window edges, sounds, speech bubbles beyond the state label, multiple mascots for multiple sessions, and renaming the project.

## 6. Risks

| Risk | How likely | Mitigation |
|---|---|---|
| Touch Bar code misbehaves on a Mac without one | Low (guarded `dlsym`) | Check first thing; skip Touch Bar setup when there is no Touch Bar |
| Faint border or shadow around the transparent panel | Medium | Use `hasShadow = false`, a layer-backed clear view; test on macOS 27 |
| Redrawing 30 times a second costs CPU | Low to medium | Same timer as now; draw only when visible; pause when the window is hidden or the screen is locked. Measure CPU before and after. |
| Clicks on the transparent area around the mascot are blocked | Medium | Pass clicks through outside the mascot's shape (hit-test), or keep the window tight |
| The Done animation reaches above the mascot's usual box (confetti, raised hand) | Known | The renderer already zooms out for it; size the window with headroom |
| Typing slash commands needs Accessibility permission | Known | Unchanged from today |
| Detecting "no Touch Bar" reliably | Low | Use the Mac model, or simply offer the setting with a sensible default |

## 7. Feasibility

**Feasible, and a modest amount of work.** The drawing, animations, session tracking, usage and command list already exist and are independent of the Touch Bar. The new code is about one window class, mouse handling, a details popover and menu items: roughly 250 to 400 lines of Swift, plus README updates. No new dependencies, no network access, and the build stays `swiftc` with Cocoa.

Testing note: there are no automated tests in the repo yet. The plan would add a small check that builds the app and renders each mood into an image off-screen, so the renderer can be checked without looking at the screen, plus a manual check in the live app.

## 8. Open questions for you

1. **Option A (desktop mode in the same app)?** Or do you prefer B or C?
2. **Default size and place:** about 120 × 90 pt in the bottom-right corner, OK?
3. **Over full-screen apps:** should the mascot also float over full-screen windows, or only over normal ones (default: only normal ones)?
4. **Slash commands and Stats:** as a right-click menu (proposed), or a small pop-out panel styled like the Touch Bar pages?
5. **Upstream:** is this just for you, or do you want it shaped to offer back to the original project as a pull request? It affects how much Touch Bar behaviour we keep untouched.
6. **Where docs live:** `docs/` is also the GitHub Pages website folder. Is putting `docs/specs/` and `docs/implementation/` there fine, or should they go somewhere like `design/`?
