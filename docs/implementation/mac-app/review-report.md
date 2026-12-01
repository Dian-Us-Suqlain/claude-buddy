# Review: Claude Buddy as a normal Mac app, with a Claude login check
2026-12-01 · 3598585..working tree · 16 files

Changed files:
- `Sources/Setup.swift` (new): connect, disconnect, isConnected, the Claude checks, the login script, start at login
  (`SMAppService`), `launchAction`, and the `--connect` / `--disconnect` / `--start-at-login` / `--stop-at-login` modes.
- `Sources/WelcomeWindow.swift` (new): the welcome window (rows re-checked every 2 s, Done).
- `Sources/App.swift`: launch and reopen behaviour, holding the mascots until connected, menu bar icon while a window is open.
- `Sources/SettingsWindow.swift`: Claude Code section (Connect / Disconnect, Start at login), not-affiliated line, note fixed.
- `Sources/Settings.swift`: `setupDone`.
- `Sources/ClaudeWords.swift`: `systemBins`, `candidates(home:)`.
- `Sources/main.swift`: command-line modes run before the app starts.
- `build.sh`: macOS 13 target, icon, bundled hooks, ServiceManagement.
- `install.sh`: copies to `~/Applications`, uses the app instead of Python.
- `tools/make-icon.sh`, `tools/make-icon/main.swift`, `assets/AppIcon.icns` (new): the icon.
- `tests/main.swift`, `tests/run.sh`, `tests/cpu.sh`: the new checks; `-skipSetup` while measuring CPU.

| # | Severity | Where | Finding | Status |
|---|---|---|---|---|
| 1 | Major | `install.sh` (uninstall) | With no copy in `~/Applications`, uninstall used an old `build/` binary that doesn't know `--disconnect`: it would start the app and wait forever | Fixed: builds fresh first |
| 2 | Major | `Sources/App.swift` launch | The login launch was read in `applicationWillFinishLaunching`, where the launch event may not be current yet: Settings could open at every login | Fixed: read at the start of `applicationDidFinishLaunching`; the old LaunchAgent is also recognised (`XPC_SERVICE_NAME`) |
| 3 | Major | `Sources/App.swift` launch | Someone updating (hooks already connected, no `setupDone`) lost the mascot until clicking Done | Fixed: the mascots wait only while not connected, and stop waiting as soon as Connect is done; the welcome window still shows once when opened by hand |
| 4 | Major | `Sources/WelcomeWindow.swift` | People logged in by an API key in the environment, Bedrock or Vertex, with no transcripts yet, could never finish setup | Fixed: "Continue anyway" whenever not seen as logged in |
| 5 | Major | `Sources/Setup.swift` `claudeInstalled` | Swapped the shared `ClaudeWords.home`, which `ClaudeWords.load()` reads on a background queue: a data race every 2 s while the welcome window is open | Fixed: `candidates(home:)` takes the folder |
| 6 | Minor | `Sources/Setup.swift` `LoginItem.set` | Turning off with status `.notFound` threw (an alert at Done with the box unticked); `.requiresApproval` left the box unticked with no word why | Fixed: unregister only when registered; approval needed → says so and opens Login Items |
| 7 | Minor | `install.sh` (uninstall) | A failing disconnect (broken `settings.json`) stopped uninstall halfway under `set -e` | Fixed: the app and LaunchAgent are removed anyway, and it says the hooks are still there |
| 8 | Minor | `Sources/Setup.swift` `disconnect` | A hook event whose value isn't a list was deleted | Fixed (check added) |
| 9 | Minor | `Sources/WelcomeWindow.swift` | Each 2 s refresh parsed `~/.claude.json` (273 KB here) and `settings.json` twice | Fixed: checked once per refresh, shared by the rows and Done |
| 10 | Note | `Sources/ClaudeWords.swift` | Doc comment for `candidates()` had slid onto `systemBins` | Fixed |
| 11 | Note | `Sources/Setup.swift` `runCommandLineMode` | `--disconnect` with no `settings.json` still prints "hooks were removed" | Left: harmless |

**Verdict:** ready for your live test, after the fixes above. `test-feature` was run again: 263 checks passed, 0 failed.

## Checklist
- Matches the spec and plan: ok. Additions beyond the plan: the mascots wait only while not connected (#3), and
  "Continue anyway" for any login the check can't see (#4). The README update is left for the docs step (7).
- Correct on real inputs: #3, #4, #8; a symlinked `settings.json` stays a link (check); a broken one is never written.
- Errors: #6, #7; connect/disconnect failures are shown in plain words (alerts, stderr).
- Concurrency and lifetimes: #5; the welcome timer stops when the window closes; closures don't keep windows alive.
- Builds that differ: ok. Checked in the real configuration (the signed Release build, `-O`, macOS 13 target).
- Secrets and privacy: ok. `primaryApiKey` is only checked for presence (a check proves its value isn't stored);
  writing `settings.json` atomically keeps its file mode (checked: 0600 stays 0600); nothing leaves the Mac.
- Untrusted input: ok. `settings.json` and `~/.claude.json` are parsed with type checks; the login script quotes the
  path (check with a `'` in it).
- Tests: ok. 61 new checks; start at login and the clicks are in your live test (they need a real log-in and UI).
- Performance: #9; the hold re-checks the connection every 2 s only while not connected.
- Docs: README pending (step 7); plan and test report updated.
- Fits in: ok. Same window style as Settings (`ActionBox`, stack views), same comment style.
- Leftovers: ok. No probes or debug logging; scratch output deleted.

## Built-in code review
Ten findings: #1, #2, #3, #4, #6, #7, #8, #9 and #10 above were confirmed and fixed. One wasn't changed:
- "`refreshScriptsIfNeeded` overwrites the scripts the original Touchbar Claude shares": the old `install.sh` already
  copied Claude Buddy's scripts over them on every install, so this keeps that behaviour rather than adding a new
  risk. If Touchbar Claude puts its own copies back, Claude Buddy shows "Connect" again, which restores them.

## Seen nearby (not changed)
- None.
