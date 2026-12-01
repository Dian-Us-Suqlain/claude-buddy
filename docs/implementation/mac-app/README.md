# Plan: Claude Buddy as a normal Mac app, with a Claude login check

Spec: [`docs/specs/mac-app.md`](../../specs/mac-app.md) (approved 2026-12-01: build from source for now; API-key
users count as logged in; minimum macOS 13).
Status: **approved** (2026-12-01), **done** (2026-12-01): tests [`test-report.md`](test-report.md), review [`review-report.md`](review-report.md).

## Step 1: the app icon

- `tools/make-icon.swift` (new): built like the checks (with `Sources/` except `main.swift`). It draws a macOS-style
  icon at 16, 32, 64, 128, 256, 512 and 1024 px, with @2x sizes: the standard rounded square on Apple's 1024 grid
  (824 px body, soft shadow), a warm dark background, and the idle mascot drawn by `Renderer` in the middle. Then
  `iconutil` makes `assets/AppIcon.icns`.
- The `.icns` is committed, so a build needs no extra step. The tool is rerun only when the mascot's look changes.
- `build.sh` copies it to `Contents/Resources/AppIcon.icns` and sets `CFBundleIconFile`.

## Step 2: macOS 13, and a stable place in Applications

- `build.sh`: `-target $(uname -m)-apple-macos13` and `LSMinimumSystemVersion` 13.0. This fixes the wrong 10.15 that
  the last review found.
- `build.sh` also copies the two hook scripts into `Contents/Resources/hooks/`, so the app carries what it installs.
- `install.sh`: after building, copies the app to `~/Applications/Claude Buddy.app` (`ditto`; no admin rights) and
  opens it from there. It is then in Launchpad and Spotlight, and its path no longer depends on where the repo is.

## Step 3: connecting to Claude Code from the app (no Python, no Terminal)

`Sources/Setup.swift` (new), plain functions on paths and data, so the checks can run them on a scratch home folder:

- `connect()`: copies the bundled hook scripts to `~/.claude/claudebar/`, keeps `settings.json.claudebar-backup`, and
  adds the seven hooks and the status line, by the same rules as `install.sh` today: other hooks are kept, an earlier
  Claude Buddy entry is replaced, and an existing status line that isn't ours is left alone (plan usage won't show,
  as now).
- `disconnect()`: removes only Claude Buddy's hooks and status line. As now, it leaves them in place while the
  original Touchbar Claude is installed or running (they are shared).
- `isConnected()`: all seven hooks are there and the hook script on disk matches the bundled one. After an update
  (`git pull` + `./install.sh`), the app refreshes the scripts by itself.
- `install.sh` and `install.sh --uninstall` call the app to do this (`ClaudeBuddy --connect`, `--disconnect`, which
  do the job and quit), instead of their Python. One implementation, and the uninstall no longer fails when
  `settings.json` is missing (an older bug the review listed).
- `settings.json` is written with `JSONSerialization` (pretty-printed, slashes not escaped). **It can't keep the order
  of keys**, so the file's keys may come back in a different order; nothing else changes, and the backup is next
  to it. Python kept the order; this is the one cost of dropping it.

## Step 4: the Claude checks

Also in `Setup.swift`:
- **Claude Code installed:** any of `ClaudeWords.candidates()` (native install, `~/.local/bin`, Homebrew, npm, the
  Claude app's copy).
- **Logged in:** `~/.claude.json` has an `oauthAccount` with an account id (as `ClaudeAccount` reads it now), **or**
  Claude Code has been used here with an API key: `~/.claude.json` has a `primaryApiKey` entry (only checked to be
  present: its value is never read or kept), or there are transcripts under `~/.claude/projects`.
- If `~/.claude.json` can't be read or parsed, the step says so and offers **Continue anyway**.

## Step 5: the welcome window, and opening the app

- `Sources/WelcomeWindow.swift` (new), in the style of `SettingsWindow` (an `NSStackView` of rows). It has a
  title, one line saying what Claude Buddy is, and "Not made by or affiliated with Anthropic." Then four rows, each
  with a tick or a button:
  1. Claude Code installed, or **Get Claude Code**, which opens Anthropic's setup page.
  2. Logged in to Claude, or **Log in**, which writes a small `.command` file to the app's caches folder that runs
     the found `claude`, and opens it, so Terminal shows Claude Code's own login. No Apple Events permission is
     needed.
  3. Connected, or **Connect** (step 3), with a line under it saying what will change in `settings.json`.
  4. Start at login: a checkbox, on by default (step 6).

  The rows re-check every 2 s while the window is open, so a login done in Terminal ticks by itself. **Done**
  becomes active once 1–3 are ticked; it closes the window, saves `setupDone`, and shows the mascots. "Setup
  complete" at later launches means `setupDone` and still connected: if the hooks were removed, the welcome window
  comes back.
- `Sources/App.swift`:
  - At launch, if setup isn't complete, show the welcome window, and show no mascot until it's done. The menu bar
    icon then opens the welcome window.
  - `applicationShouldHandleReopen` (opening the app again from Finder, Launchpad, Spotlight or the Dock) shows the
    welcome window if setup is incomplete, otherwise **Settings**.
  - When the app is started at login (`keyAELaunchedAsLogInItem` in the launch event), it shows no window.
  - While the welcome or Settings window is open, the menu bar icon stays visible even if "Only while Claude is
    running" would hide it, so you can see the app is on.
  - The choice of what to show is a pure function (`launchAction(setupComplete:loginLaunch:reopen:)`), for the checks.
- `Sources/SettingsWindow.swift`: a **Connected to Claude Code** row with **Disconnect** / **Connect**, the **Start at
  login** checkbox, and "Not made by or affiliated with Anthropic." Its note about the menu bar icon is corrected
  (the review found it says the icon "always stays").

## Step 6: start at login

- `SMAppService.mainApp.register()` / `unregister()` (macOS 13+). It shows up in System Settings → General → Login
  Items as "Claude Buddy".
- Moving over: if the old LaunchAgent (`~/Library/LaunchAgents/com.dianussuqlain.claudebuddy.plist`, from
  `install.sh --login`) exists, the app removes it when it registers, so it doesn't start twice. `install.sh --login`
  then calls `ClaudeBuddy --start-at-login`.

## Step 7: tests and verification

- `tests/main.swift`, new checks (scratch home folder, never the real `~/.claude`):
  - connect on an empty home, on a `settings.json` with other hooks and a status line, and on one with an older
    Claude Buddy entry: our 7 hooks once, the others untouched, the status line rule, the backup written;
  - disconnect: only ours removed; kept when Touchbar Claude is present; a missing `settings.json` is fine;
  - `isConnected` false when a hook is missing or the script differs;
  - logged in: OAuth account; API key present (and the key's value not stored anywhere); transcripts only;
    nothing; unreadable file;
  - installed: a fake `claude` in a scratch home is found, an empty home isn't;
  - `launchAction` for each combination (first run, login launch, reopen with and without setup).
- `tests/run.sh` bundle checks: the icon file and `CFBundleIconFile`, the bundled hooks, minimum system 13.0.
- `test-feature` and `review-feature`, as the workflow asks.
- **Your live test:**
  - `./install.sh`: the app is in Applications with its icon, and shows in Launchpad and Spotlight.
  - Opening it: Settings appears. With Claude not running, the menu bar icon shows while Settings is open.
  - First run, which you can simulate with `defaults delete com.dianussuqlain.claudebuddy setupDone`: the welcome
    window, Log in opens Terminal, Connect, and Done.
  - Start at login: log out and back in. The app starts with no window, and appears once in Login Items.
  - Typing slash commands: the app moved, so macOS asks for the Accessibility permission again, once.

## Files

| File | Change |
|---|---|
| `tools/make-icon.swift`, `assets/AppIcon.icns` | **new**: the icon |
| `build.sh` | icon, bundled hooks, macOS 13 target |
| `install.sh` | copy to `~/Applications`; `--connect` / `--disconnect` / `--start-at-login` instead of Python |
| `Sources/Setup.swift` | **new**: connect, disconnect, checks, start at login |
| `Sources/WelcomeWindow.swift` | **new**: the welcome window |
| `Sources/App.swift` | launch and reopen behaviour, command-line modes, menu bar icon while a window is open |
| `Sources/SettingsWindow.swift` | connection and login rows, note fixed |
| `Sources/main.swift` | the command-line modes run before the app starts |
| `tests/main.swift`, `tests/run.sh` | checks above |
| `README.md` | install, first run, not affiliated (workflow step 7) |

Estimated size: about 600–700 lines of Swift with the checks.

## Not in this plan
- A download (`.dmg`), notarization, Homebrew, automatic updates: later, if you join the Apple Developer Program.
- A Dock icon while running: it stays a menu bar app.
