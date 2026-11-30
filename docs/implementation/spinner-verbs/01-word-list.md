# Step 1: The word list (`Sources/ClaudeWords.swift`, new)

## 1a. Find Claude Code

`ClaudeWords.candidates() -> [URL]`, first readable one wins:

1. `~/.local/share/claude/versions/*`: the newest version (compare `2.1.332`-style names numerically, not as text).
2. `~/.local/bin/claude`, `/opt/homebrew/bin/claude` and `/usr/local/bin/claude`, with symlinks resolved. An npm install resolves to `…/node_modules/@anthropic-ai/claude-code/cli.js`, which holds the same array as plain text.
3. The Claude app's own Claude Code. Its folder is confirmed at the start of implementation by listing `~/Library/Application Support/Claude/` (the app's process paths contain `/Application Support/Claude/`, see `Presence.swift`). If no copy is found there, this candidate is dropped.

## 1b. Pull out the lists

`ClaudeWords.extract(from: URL) -> (working: [String], done: [String])?`

- Read the file in 8 MB chunks (the native binary is about 200 MB), keeping a 4 KB overlap so a marker split between chunks is still found. Stop once both lists are found.
- Working list: find `["Accomplishing","Actioning",` and read up to the closing `]`.
- Done list: find `["Baked","Brewed",` and read up to the closing `]`.
- Parse the JavaScript string literals: `"…"` entries separated by commas, with the escapes `\xHH`, `\uHHHH`, `\'`, `\"` and `\\` (the done list uses `Saut\xE9ed`).
- **Validate** before use. Each list must have at least 20 entries (working) or 4 (done), and every entry 1–30 characters of letters, apostrophes, hyphens and spaces. Anything else means the format changed: treat it as not found.

## 1c. Cache

- Remember the result in `~/Library/Caches/com.dianussuqlain.claudebuddy/claude-words.json`, keyed by the program's path, size and modified date. The ~200 MB file is only re-read when Claude Code is updated.
- Done once at launch on a background queue, and again when Claude is noticed starting (`checkForClaude` waking the app), in case Claude Code updated meanwhile. Until the first read finishes, the fallback list is used.

## 1d. Your `spinnerVerbs`

- Read `spinnerVerbs` from `~/.claude/settings.json` (your user settings), re-read when the file's modified date changes.
- Apply Claude Code's rule exactly. "append" gives Claude Code's list plus yours. "replace" gives yours only, falling back to Claude Code's list if yours is empty. A missing or malformed setting means Claude Code's list.
- **Limit:** project-level settings (`<project>/.claude/settings.json`) are not read. The app reading project folders can bring up macOS permission prompts (the same reason the hook lists project commands instead). Noted in the README.

## 1e. Fallback

If no Claude Code is found, or extraction fails validation, use our own 28 words (the existing `SpinnerVerbs.all`), still with your `spinnerVerbs` applied. There is no done list in that case (step 3 falls back too). One `NSLog` line at start says which source is in use ("Claude Code 2.1.332: 187 words" or "built-in: 28 words").

## Public API (used by steps 2 and 3)

```swift
enum ClaudeWords {
    static var working: [String]          // after spinnerVerbs; never empty
    static var done: [String]             // [] when unknown
    static var source: String             // for the log and the tests
    static func refresh()                 // background re-read if the program changed
    static func doneWord(forUUID: String) -> String?   // step 3
}
```
