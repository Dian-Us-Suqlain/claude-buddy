# Step 3: "Cooked for 1m 32s" (`Sources/Details.swift`, `Sources/ClaudeWords.swift`, `Sources/App.swift`)

## 3a. Read it from the transcript

`TranscriptReader.apply` also handles `{"type":"system","subtype":"turn_duration"}` lines (sidechain lines are already skipped), and remembers the last one per transcript:

```swift
struct TurnDuration { var uuid: String; var durationMs: Int; var at: Date }   // `at` from "timestamp"
```

It's exposed through `SessionDetails` (a new `lastTurn: TurnDuration?`), which `StatusModel.detailInfo()` already reads for the focus session.

## 3b. The same word as Claude Code

`ClaudeWords.doneWord(forUUID:)` copies Claude Code's choice exactly:

```swift
// Claude Code: h = (h << 5) - h + charCode | 0 over the uuid's UTF-16 units; word = list[(h >>> 0) % count]
var h: Int32 = 0
for u in uuid.utf16 { h = (h &<< 5) &- h &+ Int32(u) }
return done.isEmpty ? nil : done[Int(UInt32(bitPattern: h) % UInt32(done.count))]
```

## 3c. The line

Duration format as Claude Code prints it. Expected: under a minute "12s", under an hour "1m 32s", else "1h 4m", which matches our existing `StatusModel.duration`. **Confirmed at the start of implementation** against Claude Code's own formatting function (rounding included), and copied if it differs. A test pins the result.

In `scene()` for `.done`:

| Situation | Subtitle |
|---|---|
| A `turn_duration` from **this** turn (timestamp after the session's `workStart`), and the done list is known | **"Cooked for 1m 32s"** (word from 3b, duration from `durationMs`) |
| No such line yet (Claude Code writes it a moment after the Stop hook), or the done list is unknown | "Finished in 1m 32s" (today's text, from the hook's times). It switches to the Claude Code line as soon as the transcript has it, usually within a second |
| Preview animation | A random done word: "Brewed for 12s" |

The title stays **"Done!"** (it labels the flag-waving animation).
