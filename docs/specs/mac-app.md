# Spec: Claude Buddy as a normal Mac app, with a Claude login check

Status: **approved** (2026-12-01), **done** (2026-12-01, live-tested). Decisions: build from source for now (A), no Apple Developer Program yet; API-key users count as logged in; minimum macOS 13.

## The request

People should be able to start Claude Buddy like any Mac app: an app icon in Applications (and Launchpad,
Spotlight, the Dock if they put it there) that they open to turn it on. The first time, it should ask them to
be logged in to Claude.

## How it works today

- To install, people clone the repo and run `./install.sh` (Xcode or the Command Line Tools needed). That
  builds `build/Claude Buddy.app` in the repo folder, copies the Claude Code hooks to `~/.claude/claudebar/`,
  adds them to `~/.claude/settings.json`, and with `--login` adds a LaunchAgent.
- The app has **no icon** (the generic app icon shows) and is a menu bar app (`LSUIElement`, no Dock icon).
- Opening it a second time does nothing visible. With the default "Only while Claude is running", someone
  who opens it while Claude isn't running sees **nothing at all**, and can't tell it worked.
- It already knows who is logged in to Claude Code: it reads the account name and email from
  `~/.claude.json` (`oauthAccount`). It never reads or uses login tokens, and never talks to Claude's servers.

## How other menu bar apps do it

Apps like Rectangle, Stats or Maccy ship as a normal app in Applications with their own icon, stay out of the
Dock while running, and **show their settings window whenever you open the app again**. The first run shows a
short welcome window that asks for what the app needs (permissions, start at login). Start at login uses
`SMAppService.mainApp` (macOS 13+), which also shows the app in System Settings → Login Items. They are
handed out as a notarized download (a `.dmg` or `.zip` on GitHub Releases) and often a Homebrew cask.

## What "log in to Claude" can and can't mean

- **Can't:** Claude Buddy can't offer its own "Sign in with Claude". Anthropic's terms don't allow other
  developers' apps to offer Claude.ai login or to use people's Free, Pro or Max login on their behalf
  ([Claude Code legal and compliance](https://code.claude.com/docs/en/legal-and-compliance)). It also has no
  reason to: Claude Buddy never sends anything to Claude.
- **Can:** require that **Claude Code is installed and logged in on this Mac**, which is what the mascot
  needs to show anything. If it isn't, Claude Buddy sends people to Claude Code's own login (it opens
  Terminal running `claude`, whose first screen is the login) and moves on by itself once `~/.claude.json`
  shows an account. Passwords and tokens stay with Claude Code.

## Proposal

### 1. App icon
A Mac-style icon made from the mascot itself: the pixel mascot on a rounded square, drawn by the app's own
`Renderer` at every icon size by a small script (`tools/make-icon.swift` → `iconutil` → `AppIcon.icns`),
so it matches the mascot exactly and needs no design tool. `build.sh` adds it to the app
(`CFBundleIconFile`). The menu bar and desktop mascots are unchanged.

### 2. Opening the app does something visible
- Not set up yet → the **welcome window** (below).
- Set up → the **Settings window**. Opening it also shows the menu bar icon even while Claude isn't running
  (for as long as Settings is open), so people can see it's on.
- Still no Dock icon while it runs (a menu bar app), like today.

### 3. Welcome window (first run, and whenever setup is incomplete)
A short checklist, each step with one button, re-checked live:
1. **Claude Code installed**: found in the usual places (the same search `ClaudeWords` uses). If not:
   "Get Claude Code" opens Anthropic's install page.
2. **Logged in to Claude**: `~/.claude.json` has an account. If not: "Log in" opens Terminal with `claude`.
   Ticks itself when the file changes.
3. **Connect to Claude Code**: adds Claude Buddy's hooks so it can see what Claude is doing. It shows what
   will change in `~/.claude/settings.json`, keeps a backup, and does the same as `install.sh` does now
   (ported to Swift, so a downloaded app needs no Terminal). A **Disconnect** button in Settings removes them.
4. **Start at login** (on by default): `SMAppService.mainApp`.

The mascot appears once 1–3 are done. Until then, the menu bar icon (still showing) opens the welcome window.

### 4. Getting it onto other people's Macs
| Option | What people do | What it needs from you |
|---|---|---|
| **A. Build from source** (now) | Clone and run `./install.sh`; it now also copies the app to `~/Applications`, so it's in Launchpad and Spotlight | Nothing new. Apps built on the Mac aren't quarantined, so they open without warnings |
| **B. Download** (recommended for people who don't code) | Download a `.dmg` from GitHub Releases, drag to Applications, open | Apple Developer Program (US$99 a year) for a Developer ID certificate; each release signed with the hardened runtime and notarized (`notarytool`). Without it, macOS blocks the app on first open, and since September 2026 Homebrew no longer accepts casks that fail Gatekeeper |
| C. Mac App Store | — | Not feasible: the App Store sandbox doesn't allow reading `~/.claude`, changing Claude Code's settings, or typing commands into other apps |

Proposed: build 1–3 and option A now. Option B is a later step, once you decide about the Apple Developer
Program; 1–3 are needed for it either way. Automatic updates for downloaded copies (Sparkle) are out of scope.

## Risks

- **Looking official.** The name "Claude" and Claude Code's mascot on an app icon could make people think
  Anthropic made it. The About box, the welcome window and the README will say plainly that Claude Buddy is
  not made by or affiliated with Anthropic.
- **Editing Claude Code's settings from the app** must be as careful as `install.sh`: never drop other
  hooks or a custom status line, always keep a backup. The existing install checks move over.
- **Minimum macOS** goes from 10.15 to 13 for `SMAppService`. Macs on 12 or older could keep the LaunchAgent
  instead, at the cost of a second code path.
- `~/.claude.json` is Claude Code's own file, and its layout can change. If the account can't be read, the
  login step says so and offers "Continue anyway", rather than locking people out.


## Decisions (2026-12-01)

1. **Distribution:** build from source (A) for now. The Apple Developer Program is not needed for that, or
   for running it on your own Mac. It is only needed later for a download that opens without warnings (B).
2. **API-key users** count as logged in, when Claude Code has been used on this Mac.
3. **Minimum macOS 13** (for `SMAppService`).
