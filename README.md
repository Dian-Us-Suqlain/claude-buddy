# Claude Buddy

A little Claude mascot for your Mac that shows what Claude Code is doing, so you can see at a glance whether Claude is working, needs you, or is done.

Works with Claude Code in **Terminal** (and editors like VS Code) and in the **Claude desktop app**. No Touch Bar needed.

Claude Buddy is an independent project. It is not made by, endorsed by or affiliated with Anthropic.

## Where it shows

Pick any mix in **Settings** (menu bar icon → Settings…, or ⌘,):

| Mode | What you get |
|---|---|
| **Desktop mascot** | A small floating mascot, bottom-right by default. Stays on top, on every desktop, and over full-screen apps if you like. Drag it anywhere |
| **Menu bar mascot** | The mascot animated in your menu bar |
| **Touch Bar** | On MacBook Pros that have one |

On a Mac without a Touch Bar, the desktop and menu bar mascots are on from the start.

## What it tells you

| Mascot | Meaning | What to do |
|---|---|---|
| **Ready** | A Claude session is idle, waiting for your next prompt | Type your prompt in your Claude window (Terminal or the Claude app), not in the mascot |
| **Building** (hammering) | Claude is working; the text says what it's doing and for how long | Nothing, carry on |
| **Needs you** (hops, speech bubble) | Claude is asking for permission | Click the mascot to jump to that session |
| **Done!** (waves a flag) | Claude finished | Click to jump back and read the result |

## Using it

- **Click** the mascot: brings the app running your Claude session to the front.
- **Hover** over it, or **right-click** it: a small panel pops out with three tabs:
  - **Details:** model, context used, 5-hour and weekly plan usage, project and branch.
  - **/ Commands:** every slash command (built-in, yours, your project's and your plugins'). Search, then click one (or press Return) and it's typed into Claude for you.
  - **Stats:** plan usage with reset times, and today's tokens, prompts and sessions.
- **Menu bar icon:** opens the same panel (or the menu, while the desktop mascot is showing). Right-click it for the menu: Settings, Preview animation, Quit.

It appears when Claude is running and tucks itself away a few seconds after Claude quits. To keep it showing, turn off **Only while Claude is running** in Settings.

## Install

You need a Mac on macOS 13 or later, and Xcode or the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/Dian-Us-Suqlain/claude-buddy.git
cd claude-buddy
./install.sh --login
```

This builds the app and puts it in `~/Applications`, so it's in Launchpad and Spotlight. It adds small hooks to `~/.claude/settings.json` so Claude Code reports what it's doing (your file is backed up first as `settings.json.claudebar-backup`), opens Claude Buddy, and with `--login` starts it at every login. Leave out `--login` and you can turn that on later in Settings.

**First run:** a short welcome window checks that Claude Code is installed, that you're logged in to Claude (**Log in** opens Terminal with `claude`), and that Claude Buddy is connected to Claude Code (**Connect**). The mascot shows up once it's connected. If you use an API key, Bedrock or Vertex, choose **Continue anyway**.

**Settings:** open Claude Buddy again from Launchpad or Spotlight (or its menu bar icon). The **Claude Code** section has **Connect** / **Disconnect** (adds or removes the hooks) and **Start at login**.

**Typing slash commands:** the first time you pick a command, macOS asks to let Claude Buddy control your computer. Turn it on in **System Settings → Privacy & Security → Accessibility**, then pick the command again. It only ever types the command you picked, into the app running Claude.

**Already have a status line?** The installer keeps yours, so plan usage won't show. To get it, add this near the top of your status line script:

```bash
input=$(cat)
[ -x "$HOME/.claude/claudebar/claudebar-statusline.sh" ] && printf '%s' "$input" | "$HOME/.claude/claudebar/claudebar-statusline.sh"
```

## Update

```bash
cd claude-buddy && git pull && ./install.sh --login
```

## Uninstall

```bash
./install.sh --uninstall
```

Quits Claude Buddy and removes the hooks, the status line, the login item, its files in `~/.claude/claudebar` and the app in `~/Applications`. Hooks of your own in `settings.json` are kept.

## How it works

- `hooks/claudebar-hook.sh` runs on Claude Code's hooks and writes each session's state to `~/.claude/claudebar/sessions`.
- `hooks/claudebar-statusline.sh` saves plan usage and context from Claude Code's status line. It prints nothing.
- The app (`Sources/`) reads those files and the session transcripts in `~/.claude/projects`. It makes no network requests; nothing leaves your Mac.

| File | What's in it |
|---|---|
| `Sources/App.swift` | Session tracking, menu bar, modes, sending commands |
| `Sources/DesktopMascot.swift` | The floating desktop mascot |
| `Sources/MenuBarMascot.swift` | The animated menu bar mascot |
| `Sources/PopoutPanel.swift` | The Details / Commands / Stats panel |
| `Sources/Settings.swift`, `SettingsWindow.swift` | Preferences and the Settings window |
| `Sources/Setup.swift`, `WelcomeWindow.swift` | Connecting to Claude Code, the login check, start at login, and the welcome window |
| `Sources/Mascot.swift` | The mascot and its animations |
| `Sources/Commands.swift`, `Stats.swift`, `Details.swift`, `Presence.swift` | Slash commands, usage, session details, noticing Claude start and quit |

Run the checks with `./tests/run.sh`.

## License

MIT. See [LICENSE](LICENSE).
