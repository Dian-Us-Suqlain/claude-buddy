# Step 5: New app identity and the new public repo

(Name below is the proposal in README.md; swap it if you choose another.)

## App identity

| | Before | After |
|---|---|---|
| App | `Touchbar Claude.app` | `Claude Buddy.app` |
| Executable | `TouchbarClaude` | `ClaudeBuddy` |
| Bundle ID | `com.touchbarclaude.app` | `com.dianussuqlain.claudebuddy` |
| LaunchAgent | `com.touchbarclaude.app.plist` | `com.dianussuqlain.claudebuddy.plist` |
| Data folder | `~/.claude/claudebar/` | **unchanged** (hooks and data stay compatible) |

A new bundle ID means its own Accessibility permission and its own preferences, so it never clashes with the original app.

`build.sh`: new names; signing unchanged (Apple Development certificate if present, otherwise ad-hoc).

`install.sh`:
- New names, plus `--uninstall` for the new LaunchAgent.
- **No longer refuses or warns on Macs without a Touch Bar** (README currently says a Touch Bar Mac is needed).
- If the old `com.touchbarclaude.app` LaunchAgent is installed, it is left alone and a note is printed. No silent removal.

## Docs in the repo

- `README.md`: rewritten intro (works on every Mac; three modes), screenshots of the desktop mascot, the menu bar mascot and the pop-out panel (taken by me from the running app), the Settings window, install for any Mac, and the existing Touch Bar section kept.
- **Licence:** `LICENSE` names you, and keeps the MIT notice of the code it builds on (an MIT requirement).
- `docs/index.html` (the GitHub Pages site): updated name and intro, or left out of the first release. **Your call at hand-over.**
- `CHANGELOG.md` (new): first entry for this release.

## Git and GitHub

- Work happens on a branch in this folder (decision 6). History is kept, so authorship of the original work stays visible.
- When you say so (workflow step 7):
  1. `git remote rename origin upstream` (the original repo stays reachable for future pulls).
  2. `gh repo create Dian-Us-Suqlain/claude-buddy --public --source . --remote origin` with a short description.
  3. Push `main`. No force-push.
  4. Tell you what GitHub shows (URL, default branch, last commit).
- Commit messages carry **no** Claude attribution lines (your global rule).
