# Spec: a better app icon

Status: **approved** (2026-12-01), **done** (2026-12-01). Decision: **B (warm light)**, its cream nudged away from Anthropic's colours.
D (Icon Composer) not now.

## The request
"Can we have a better app icon?" The icon made in the Mac app task (`assets/AppIcon.icns`, drawn by
`tools/make-icon/main.swift` with the app's own mascot code) works, but looks plain.

## What's wrong with the current icon
- **Flat and muddy:** one dark-brown gradient, no light or depth. Next to other Dock icons it looks unfinished.
- **Says little:** it's the mascot on a square. Nothing suggests "a buddy that shows what Claude is doing".
- **Small sizes are fine:** the pixel mascot reads well at 16 and 32 px. That's worth keeping.

What macOS does with it (checked on this Mac, macOS 27.2, by asking `NSWorkspace` for the icon the way Finder and the
Dock show it): **no grey box.** macOS 26 and later put old-style icons whose shape doesn't match Apple's template
inside a grey box [1][2]; ours matches, so macOS only masks it to its own rounded square, adds the glass rim and
enlarges the art a little. So this is a design change, not a fix.

## How others do it
- Apple's guidance: one simple, recognisable subject, a little depth and light, a background that sets it apart in the
  Dock, and the same picture at every size.
- macOS 26 and later prefer **Icon Composer** icons (`.icon`): layered art that macOS turns into Liquid Glass, with
  dark, clear and tinted versions made for you. Xcode 27.2 on this Mac has Icon Composer and `actool`.

## Options

Concepts (drawn with the real mascot code; bottom row: 64, 32 and 16 px on a dark strip):

![Concepts](app-icon/concepts.png)

| | Look | Good | Not so good |
|---|---|---|---|
| **A. Polished dark** | Richer warm charcoal, an orange glow behind the mascot, a soft floor shadow, light from above | Closest to now; calm; fits a dark Dock | At 32 px and below it looks almost the same as now |
| **B. Warm light** | Soft cream, the mascot the only colour, a soft floor shadow | Stands out most in the Dock and in lists; clearest at 16 px | Cream and Claude orange are close to Anthropic's own colours: more "looks official" (see Risks) |
| **C. Terminal buddy** | Dark terminal, a happy mascot above a `❯` prompt and cursor | Says "Claude Code" the most | Prompt turns to noise at 32 px and below; happy eyes change its character; busier |
| **D. Icon Composer (`.icon`)** | Any of A–C, built as layers (background + mascot) for Liquid Glass | Proper dark, clear and tinted versions on macOS 26+ | Needs full Xcode to make (not just the Command Line Tools); keeping a separate `.icns` for macOS 13–25 is reported to be unreliable with recent Xcode [3][4]; more work for a small gain |

All of A–C stay as they are now: drawn in code by `tools/make-icon/main.swift`, the `.icns` committed, so building
the app needs nothing new. Only that file and `assets/AppIcon.icns` change (plus a README screenshot if wanted).

**Recommendation: B (warm light)**, with its colours nudged away from Anthropic's (a slightly warmer, less "paper"
cream), because it's the one that clearly improves the icon where people see it most: small, in the Dock and in
Finder. If you'd rather stay dark, A. D later, only if the tinted/dark Dock look matters to you.

## Risks
- **Looking official** (from the Mac app spec): B uses colours close to Claude's own. The README and About box already
  say Claude Buddy isn't Anthropic's; a cream that's a little warmer keeps some distance.
- **The icon cache:** after replacing the icon, Finder and the Dock may keep showing the old one until the app is
  re-installed (`./install.sh` already does a fresh copy) or the Dock restarts. Worth a line in the troubleshooting
  note if it happens.
- **Art changed by macOS:** macOS 26+ enlarges the art inside its mask. The concepts leave margin for that; the final
  one will be checked the same way as above (the system's own rendering), not just the file.

## Not in scope
- A new mascot, or changing the mascot in the app itself.
- A downloadable, notarised release (still waiting on the Apple Developer Program decision).

## Open questions
1. Which direction: **A**, **B**, **C**, or a mix (for example B's background with A's glow)?
2. Do you want **D** (Icon Composer) now, later, or not at all?

## Sources
1. [9to5Mac: fixing gray box icons on macOS Tahoe](https://9to5mac.com/2025/08/08/macos-tahoe-fix-gray-box-icons/)
2. [heise: Icons in macOS 26, the "squircle" prison](https://heise.de/-11075561)
3. [Michael Tsai: separate icons for macOS Tahoe vs earlier](https://mjtsai.com/blog/2025/08/08/separate-icons-for-macos-tahoe-vs-earlier/)
4. [Apple Developer Forums: Icon Composer icons for older macOS versions](https://developer.apple.com/forums/thread/794485)
