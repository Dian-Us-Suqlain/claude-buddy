# Test report: Claude Buddy as a normal Mac app, with a Claude login check
2026-12-01, 09:11 PKT · 3598585 (mac-app) · uncommitted changes: yes (the whole feature)

Detected: a Swift macOS app built by `build.sh`, with its checks in `tests/run.sh`. There is no `docs/testing.md`,
and none of the iOS, Expo, Node or Python recipes apply.

| # | Check | Command | Result | Detail |
|---|---|---|---|---|
| 1 | Build, bundle, checks, hook | `./tests/run.sh` | PASS | Built and signed; `ok bundle: id, executable, icon, hooks, macOS 13` (incl. `vtool` minos 13.0); **262 checks passed, 0 failed** (60 new: connect, disconnect, isConnected, login, installed, launch action); hook 5/5 |
| 2 | Shell syntax | `sh -n` on `build.sh`, `install.sh`, `tests/run.sh`, `tests/cpu.sh`, `tools/make-icon.sh`, `hooks/*.sh` | PASS | 7/7 |
| 3 | Command-line modes | built app with `HOME` and `CFFIXED_USER_HOME` set to a scratch folder | PASS | see below; the real `~/.claude/settings.json` had the same checksum before and after |
| 4 | Live launch, first run | built app on a scratch home, 12 s | PASS | Still running at 12 s, 0.0% CPU; log `desktop=1 menuBar=1 touchBar=0`; welcome window shown (checked by screenshot); no mascot before setup; no crash report |
| 5 | Icon | `tools/make-icon.sh`, then `sips` to view | PASS | rounded square, warm dark background, idle mascot centred |
| 6 | iPhone | — | NOT RUN | Not applicable: a Mac app |

**Verdict:** all passed. Things only you can check live are listed under "Not run".

## Re-run after the review fixes (2026-12-01, 09:30 PKT)

| # | Check | Result | Detail |
|---|---|---|---|
| 1 | `./tests/run.sh` | PASS | bundle ok; **263 checks passed, 0 failed** (one added for review #8); hook 5/5 |
| 2 | `sh -n install.sh` | PASS | |
| 3 | Live launch on a scratch home, 8 s | PASS | still running, 0.0% CPU, no crash report |

## Command-line modes (check 3)

Scratch `settings.json` with `model` and a `Stop` hook of its own (`afplay x`):
- `--connect`: exit 0, "Claude Code hooks installed in …/settings.json (backup: settings.json.claudebar-backup)";
  both scripts in `.claude/claudebar`; 7 `claudebar-hook` commands; the `afplay` hook kept.
- `--disconnect`: exit 0; the file is back to `model` + the `afplay` hook (keys now sorted, as the plan says);
  `.claude/claudebar` removed.
- A broken `settings.json` (`broken{`): `--connect` exits 1 with "isn't valid JSON, so it was left as it is", and the
  file is unchanged.
- No `settings.json`: `--disconnect` exits 0 and doesn't create one. (It still prints "hooks were removed", which is
  harmless but could say less.)

## Not run
- **Start at login** (`SMAppService`) and the `keyAELaunchedAsLogInItem` launch: need a real log-out and log-in.
- **`./install.sh`** into `~/Applications`, Launchpad, Spotlight: not run, so your installed copy and real settings
  weren't touched; it's in your live test.
- **Log in** opening Terminal, **Connect**/**Done** clicks, reopen showing Settings: UI clicks, in your live test.
- **CPU** (`tests/cpu.sh`): no drawing code changed. It now passes `-skipSetup YES` so the welcome window doesn't hold
  the mascots while measuring.

## After hand-over (2026-12-01)

- **Build warnings:** `activateIgnoringOtherApps` (deprecated in macOS 14) warned now that the target is macOS 13.
  Both call sites in `Sources/App.swift` now use `NSRunningApplication.bringToFront()`, which adds that option only
  on macOS 13. `./tests/run.sh`: 0 warnings, **263 passed, 0 failed**, hook ok.
- **Live install (by you):** `./install.sh` from `mac-app` installed `~/Applications/Claude Buddy.app`, connected the
  hooks (backup kept) and opened it; you confirmed it works. Afterwards: one copy running (from `~/Applications`), no
  LaunchAgent left in `~/Library/LaunchAgents`, 7 `claudebar-hook` lines in `settings.json` (no duplicates).
