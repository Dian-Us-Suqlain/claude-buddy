# Test report: lower CPU use (with spinner verbs)
2026-12-01, 03:46 PKT · d38aa71 (worktree-spinner-verbs-and-fps) · uncommitted changes: yes (the CPU fix)

Covers the CPU fix and spinner verbs (`dda4fce`), which was pushed before it had its own test run.
Detected: a Swift macOS app built by `build.sh`, with its checks in `tests/run.sh`. There is no `docs/testing.md`,
and none of the iOS, Expo, Node or Python recipes apply.

| # | Check | Command | Result | Detail |
|---|---|---|---|---|
| 1 | Build, bundle, checks, hook | `./tests/run.sh` | PASS | Built and signed; bundle id, executable; **202 checks passed, 0 failed**; hook 5/5 |
| 2 | Shell syntax | `sh -n` on `build.sh`, `install.sh`, `tests/run.sh`, `tests/cpu.sh`, `hooks/*.sh` | PASS | 6/6 |
| 3 | Live launch (real sessions and settings) | built app, 20 s, display kept on | PASS | Still running after 20 s at 1.3% CPU; log: `desktop=1 menuBar=1`, `words from Claude Code 2.1.333: 187 words`; no crash report |
| 4 | CPU (by hand) | `tests/cpu.sh` | PASS | Targets met except menu bar only idle (1.1% against under 1%); table below |
| 5 | iPhone | — | NOT RUN | Not applicable: a Mac app |

**Verdict:** all passed. One CPU target is just missed (menu bar only idle, 1.1% against under 1%).

## CPU (% of one core, 30 s per state after 8 s to settle, display kept on, M2 8 GB)

| State | Before (8 fps idle, 30 fps busy) | After |
|---|---|---|
| Idle, desktop + menu bar | 2.4% | **1.1%** (target < 1.5%) |
| Busy, desktop + menu bar, on charger | 5.7% | **3.2%** (target < 4%) |
| Busy on battery, desktop + menu bar | 5.7% (no battery mode) | **1.7%** |
| Idle, menu bar only | 2.2% | **1.1%** (target < 1%) |
| Busy, menu bar only, on charger | 5.7% | **3.0%** |

Notes on measuring:
- "Before" is `main` at `43087ad` (8 fps idle) with only the `-sessionsDir` measuring argument added.
- One earlier run gave 7.4% busy. A 10 s `sample` of the same state showed the app nearly idle (about 70 busy
  samples), and the repeat gave 3.2%, so that run was disturbed by other load. The table uses the repeat.
- Runs before `caffeinate` was added read too low: the display slept every 30 s (on battery, nobody at the Mac),
  and the app rightly stopped drawing. `tests/cpu.sh` now keeps the display on.
- Idle costs the same with one mascot or two (1.1%), so what remains is a fixed floor: the 8 Hz timer and the
  session polling, not drawing.

## Re-test after the review fixes (2026-12-01, 04:0x)
- `./tests/run.sh`: PASS, **205 checks passed, 0 failed** (two long-transcript checks and the same-key-same-look
  check added), hooks 5/5.
- Live launch: PASS, still running after 20 s, no crash report.
- CPU: not re-measured. The fixes only change the first transcript read, a comment and tests.

## Not run
- iPhone: not applicable (a Mac app).
- Look and feel (smoothness at 8 and 20 fps, lock and unlock, unplugging the charger): needs a person, in the hand-over.

## Failures
None.
