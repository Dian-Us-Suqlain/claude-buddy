# Test report: a better app icon (B, warm light)
2026-12-01, 22:50 PKT · b745017 (mac-app) · uncommitted changes: yes (the whole feature)

Detected: a Swift macOS app built by `build.sh`, with its checks in `tests/run.sh`. There is no `docs/testing.md`,
and none of the iOS, Expo, Node or Python recipes apply.

| # | Check | Command | Result | Detail |
|---|---|---|---|---|
| 1 | Build, bundle, checks, hook | `./tests/run.sh` | PASS | `ok bundle: id, executable, icon (10 sizes), hooks, macOS 13`; **263 checks passed, 0 failed**; hook ok; 0 warnings |
| 2 | New icon check can fail | its loop on an `.icns` with only 2 sizes | PASS | reports the 8 missing sizes |
| 3 | Shell syntax | `sh -n tests/run.sh tools/make-icon.sh` | PASS | 2/2 |
| 4 | Icon is reproducible | `tools/make-icon.sh`, then `cmp` with the committed `.icns` | PASS | byte-identical |
| 5 | How macOS shows it | `NSWorkspace.icon(forFile:)` on the built app | PASS | no grey box; macOS adds its glass rim; mascot keeps a margin after macOS enlarges the art. See [`old-vs-new.png`](old-vs-new.png) (1024, 64, 32, 16 px) |
| 6 | Live launch | built app on a scratch home, 8 s | PASS | still running at 8 s, 0.3% CPU, no crash report |
| 7 | iPhone | — | NOT RUN | Not applicable: a Mac app |

**Verdict:** all passed. Your look in the Dock is listed under "Not run".

## Not run
- **Dock, Launchpad and Finder after `./install.sh`:** your live look; not installed here so your copy isn't touched.
  If the Dock keeps the old icon, `killall Dock`.
- **CPU** (`tests/cpu.sh`): no app code changed, only the icon.

## Re-run after the review fixes (2026-12-01)

| # | Check | Result | Detail |
|---|---|---|---|
| 1 | `./tests/run.sh` | PASS | bundle ok (icon equal to `assets/AppIcon.icns`, 10 sizes); **263 passed, 0 failed**; hook ok; 0 warnings |
| 2 | `sh -n tests/run.sh tools/make-icon.sh` | PASS | |
| 3 | `tools/make-icon.sh`, `cmp` | PASS | byte-identical after the comment-only changes |
