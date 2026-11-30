# Implementation plan: Desktop mascot

Spec: [`docs/specs/desktop-mascot.md`](../../specs/desktop-mascot.md) (decisions in section 0)
Status: **approved 2026-11-30** (name: Claude Buddy; the "separate app" / external-apps mode is paused, see spec section 0)

## Goal

A standalone app, in a new public repo, that shows the Claude mascot in any combination of three places, chosen in a Settings window:

| Mode | Default on a Mac **without** a Touch Bar | Default on a Mac **with** one |
|---|---|---|
| Touch Bar (bar + Control Strip, as today) | off (greyed out: "No Touch Bar on this Mac") | on |
| Desktop mascot (floating window) | **on** | off |
| Menu bar mascot (animated icon) | **on** | off (static icon, as today) |

Everything else stays as it is: hooks, session tracking, usage, commands, and "Only while Claude is running".

## Steps (in order)

| # | File | What |
|---|---|---|
| 1 | [01-modes-and-settings.md](01-modes-and-settings.md) | `Settings` model, Touch Bar detection, Settings window, Touch Bar setup made optional |
| 2 | [02-desktop-window.md](02-desktop-window.md) | The floating desktop mascot window |
| 3 | [03-popout-panel.md](03-popout-panel.md) | Pop-out panel: Details, Commands, Stats |
| 4 | [04-menu-bar-mascot.md](04-menu-bar-mascot.md) | Animated mascot in the menu bar |
| 5 | [05-new-app-and-repo.md](05-new-app-and-repo.md) | New name and bundle ID, installer, README, new public GitHub repo |
| 6 | [06-tests-and-verification.md](06-tests-and-verification.md) | Automated checks and the manual check list |

## Files

| File | Change |
|---|---|
| `Sources/Settings.swift` | **new**: settings keys, defaults, Touch Bar detection, change notifications |
| `Sources/SettingsWindow.swift` | **new**: the Settings window |
| `Sources/DesktopMascot.swift` | **new**: floating `NSPanel` + mouse-driven mascot view |
| `Sources/PopoutPanel.swift` | **new**: the pop-out panel with Details / Commands / Stats tabs |
| `Sources/MenuBarMascot.swift` | **new**: renders the mascot into the status item image |
| `Sources/main.swift` | Touch Bar setup only when that mode is on; one shared frame timer drives every visible mode; `send(_:)` reports through whichever surface asked; menu gets "Settings…" (⌘,) and mode toggles; app name strings |
| `Sources/Mascot.swift` | No drawing changes. Possibly one small helper to give the mascot's bounding box for hit-testing |
| `Sources/Commands.swift` | Small: let the command list be shown in a mouse-driven list (data code unchanged) |
| `build.sh`, `install.sh` | New app name, bundle ID, LaunchAgent label |
| `tests/` | **new**: `run.sh` + Swift check program (see step 6) |
| `README.md`, `LICENSE` | Your README; `LICENSE` names you and keeps the required MIT notice |

Estimated size: about 600 to 800 new lines of Swift (larger than the spec's 250 to 400, because Settings, the menu bar mascot and the pop-out panel were added).

## Changed after hand-over

- **2026-11-30: the click-through setting was removed** at your request. With it on, the mascot ignored the mouse, and the only way back was menu bar icon → Settings…, which was too easy to miss. Clicks on the mascot's clear margins still pass through to the window behind; that isn't a setting.

## Things I will not change

- The hook scripts and the data folder `~/.claude/claudebar/`. They stay the same so session data keeps working. Shared with the original Touchbar Claude, if someone has both installed, which is harmless: both only read it.
- The mascot drawing and animations.

## Name (decided)

- App: **Claude Buddy** (`Claude Buddy.app`, bundle ID `com.dianussuqlain.claudebuddy`)
- Repo: `github.com/Dian-Us-Suqlain/claude-buddy` (public, created when you say push)
