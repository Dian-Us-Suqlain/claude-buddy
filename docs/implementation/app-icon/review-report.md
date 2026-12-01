# Review: a better app icon (B, warm light)
2026-12-01 · b745017..working tree · 8 files

Changed files:
- `tools/make-icon/main.swift`: apricot cream gradient, faint inner edge, floor shadow, mascot 5.3 px per unit with
  its feet at y = 300; `rgb`/`sRGB` helpers; header comment.
- `tools/make-icon.sh`: header comment.
- `assets/AppIcon.icns`: regenerated.
- `tests/run.sh`: the bundled icon equals `assets/AppIcon.icns`, and has all 10 sizes.
- `docs/specs/app-icon.md`, `docs/specs/app-icon/concepts.png` (new): spec and concepts.
- `docs/implementation/app-icon/` (new): plan, `old-vs-new.png`, test and review reports.

| # | Severity | Where | Finding | Status |
|---|---|---|---|---|
| 1 | Minor | `tests/run.sh` icon check | Its own `mktemp` folder was only removed at the end of the block, so an interrupted run left it in `$TMPDIR` | Fixed: unpacks into `$OUT`, which the existing trap removes |
| 2 | Minor | `tests/run.sh` icon check | Didn't check the bundled icon is the committed one; a stale 10-size icon would pass | Fixed: `cmp` with `assets/AppIcon.icns`, like the hooks |
| 3 | Note | plan, step 1 | Said the floor shadow is "250 px wide"; it's a 250 px radius (500 px wide), as in the approved concept | Fixed: plan wording (code unchanged) |
| 4 | Note | `tools/make-icon.sh`, `tools/make-icon/main.swift` | Comments said to run it only "when the mascot's look changes"; now also when the icon's design changes | Fixed |

**Verdict:** ready for your live look, after the fixes above. `test-feature` was run again: **263 checks passed,
0 failed**, bundle check (icon equal and 10 sizes) ok, 0 warnings; the icon is byte-identical after the fixes.

## Checklist
- Matches the spec and plan: ok (B, cream nudged warmer than Anthropic's ivory; no Icon Composer). Addition: #2.
- Correct on real inputs: ok. Upgrade: the Dock may keep the old icon until it reloads (`killall Dock`); noted in the
  test report.
- Errors: ok. `iconutil` failing reports all 10 sizes as missing, so it can't pass silently.
- Concurrency and lifetimes: n/a (a build-time tool).
- Builds that differ: ok. Checked in the real build and as macOS shows it (`NSWorkspace`).
- Secrets and privacy: n/a.
- Untrusted input: n/a.
- Tests: ok. The new check was shown to fail on an icon with only 2 sizes (8 reported missing).
- Performance: n/a (no app code changed).
- Docs: ok. Spec status goes to "done" after your look; README has no icon picture.
- Fits in: ok. `rgb` matches the app's own (private) helper in `Mascot.swift`; comments wrapped at the file's width.
- Leftovers: ok. Concept and scratch scripts stayed in the scratch folder.

## Built-in code review
Three findings, all nits: #1, #2 and #3 above, each verified and fixed.

## Seen nearby (not changed)
- `$TMPDIR` holds four `claudebuddy-checks-<number>` folders from 00:16 to 03:01 today, from an older version of
  `tests/run.sh` (today's names are random and cleaned up). Not deleted: `rm -rf "$TMPDIR"/claudebuddy-checks-*`.
