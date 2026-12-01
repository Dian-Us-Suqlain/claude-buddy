# Plan: a better app icon (B, warm light)

Spec: [`docs/specs/app-icon.md`](../../specs/app-icon.md) (approved 2026-12-01: B, warm light, its cream nudged away
from Anthropic's colours; Icon Composer not now).
Status: **approved** (2026-12-01), **done** (2026-12-01): tests [`test-report.md`](test-report.md), review [`review-report.md`](review-report.md).

## Steps

### 1. Draw B in the icon generator (`tools/make-icon/main.swift`)
Change only the background and the mascot's placement; the shape, its shadow, the sizes and the output stay as now.
- **Background:** a vertical gradient from `#FFF5E8` (top) to `#F5E0C6` (bottom). A warm apricot cream, warmer and a
  little more saturated than Anthropic's neutral ivory (`#F0EEE6`-like), so it doesn't read as their paper colour.
- **A thin inner edge:** a 2 px line of `#000000` at 6% just inside the shape, so the light icon doesn't melt into a
  light Finder window or a white Dock (macOS adds its glass rim on top on 26+, so it stays subtle).
- **Mascot:** the idle pose, 5.3 px per unit (now 5), feet at y = 300 on the 1024 grid, centred. This is the
  placement from the concept, which leaves room for macOS 26+ enlarging the art.
- **Floor shadow:** a soft ellipse under the feet (black, 22% at the centre, fading out; 250 px radius, so
  500 px wide and about 80 px tall), as in B.
- Small sizes: no change in approach (the same drawing scaled), since B was the clearest at 16 px in the concepts.

### 2. Make the `.icns`
Run `tools/make-icon.sh`. It writes `assets/AppIcon.icns` (10 images, 16 to 1024 px). The `.icns` stays committed, so
building the app needs nothing new.

### 3. Add one check (`tests/run.sh`, bundle section)
The bundle check only tests that the icon file exists. Add: unpack the built app's `AppIcon.icns` with
`iconutil -c iconset` into a temporary folder and check all 10 sizes are there (`icon_16x16.png` …
`icon_512x512@2x.png`). Fails loudly if the icon is ever regenerated wrongly. Also (added in review) `cmp` the
bundled icon with `assets/AppIcon.icns`, like the hooks, so a stale icon in the bundle is caught.

### 4. Docs
- `docs/specs/app-icon.md`: status → done after the hand-over.
- `docs/specs/app-icon/concepts.png` stays as the record of the choice.
- README: no change (it has no screenshot of the icon).

## Files
| File | Change |
|---|---|
| `tools/make-icon/main.swift` | Background, inner edge, mascot size and placement, floor shadow |
| `assets/AppIcon.icns` | Regenerated |
| `tests/run.sh` | Icon sizes check |
| `docs/specs/app-icon.md`, this folder | Status, test and review reports |

## How it will be verified
1. `./tests/run.sh`: everything passes, including the new icon check.
2. Look at the result at 1024, 64, 32 and 16 px on both a light and a dark background (a comparison sheet like the
   concepts, old icon beside new).
3. Look at it **the way macOS shows it**: `NSWorkspace.icon(forFile:)` on the built app, as in the spec, to confirm
   no grey box and that macOS's enlarging doesn't crowd the mascot against the edge.
4. Then the usual `test-feature` and `review-feature` runs, and your look at it in the Dock, Launchpad and Finder
   after `./install.sh`. If the Dock still shows the old icon, `killall Dock` refreshes it.
