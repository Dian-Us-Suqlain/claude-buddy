# Step 2: One word per turn, and to-dos (`Sources/App.swift`)

## 2a. One word per turn

Claude Code picks one random word when a turn starts and keeps it until the turn ends.

- `StatusModel` keeps `turnWords: [sessionId: (workStart: Double, word: String)]`.
- In `scene()` for `.working`, take the focus session (as today, the most recently updated working session). If it has no entry, or its `workStart` changed (a new prompt started a new turn), pick `ClaudeWords.working.randomElement()` and store it.
- Entries for sessions that no longer exist are dropped in `tick()`.
- Written like Claude Code, with a single ellipsis character: **"Actioning…"**. This replaces today's animated "..." that rotated words every 3.2 s.
- **Preview animation:** picks a fresh random word each time it's started.

## 2b. To-do in progress

Claude Code shows the in-progress to-do instead of the random word. Same here:

1. **Task files** (current Claude Code): `~/.claude/tasks/<focus session id>/*.json`. Take the items whose `status` is neither "pending" nor "completed", in file-number order, and use the first one's `activeForm`, else its `subject`. Whitespace is collapsed as Claude Code does.
2. **Older Claude Code:** if that folder doesn't exist, use the last `TodoWrite` call in the session's transcript (items with `content`, `activeForm`, `status`), with the same rule. `TranscriptReader` already reads each transcript incrementally; it now also remembers the latest `TodoWrite` list (step 3 adds `turn_duration` in the same pass).
3. **Cost:** the task folder is read at most once a second, only for the focus session, and only while working.

The title becomes, for example, **"Running the tests…"**. Long ones are truncated (step 4).

## 2c. Where it shows

All of these already use `scene().title`, so they follow automatically:
- the desktop status text;
- the pop-out panel header;
- the menu bar menu's status line;
- the Touch Bar.

## Not done

- The exact random word Claude Code shows mid-turn: impossible (spec section 3). Each side picks its own.
