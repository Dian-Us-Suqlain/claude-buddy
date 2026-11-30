# Implementation plan: Claude Code's own working words

Spec: [`docs/specs/spinner-verbs.md`](../../specs/spinner-verbs.md) (approved 2026-12-01, with the recommendations)
Status: **waiting for approval**

## Goal

While Claude works, the mascot shows Claude Code's own words, picked the way Claude Code picks them:

| Moment | Mascot title today | After this change |
|---|---|---|
| Working, no to-do in progress | One of our 28 words, changing every 3.2 s ("Forging...") | **One word from Claude Code's 187 (plus your `spinnerVerbs`) for the whole turn**, written like Claude Code: "Actioning…" |
| Working, a to-do in progress | Same as above | **The to-do's wording, exactly as Claude Code shows it**: "Running the tests…" |
| Done | "Done!" · "Finished in 1m 32s" | "Done!" · **"Cooked for 1m 32s"**: the same word and duration Claude Code prints for that turn |

The subtitle while working (what Claude is doing and for how long, e.g. "Running a command · 2m 4s") stays as it is.

## Findings the plan relies on (checked 2026-12-01 against Claude Code 2.1.332)

- **Word list:** inside the Claude Code program, a JavaScript array starting `["Accomplishing","Actioning",`, 187 entries. The "done" words are a second array, `["Baked","Brewed","Churned","Cogitated","Cooked","Crunched","Saut\xE9ed","Worked"]`. Note the JavaScript escape `\xE9` (é).
- **Install locations:** `~/.local/bin/claude` → `~/.local/share/claude/versions/<version>` (native install, this Mac). npm and Homebrew installs keep the same text in `cli.js` or in the binary. The Claude app's own copy: its location is unconfirmed (see step 1); if it isn't found, it's skipped.
- **`spinnerVerbs` setting:** `{ "mode": "append" | "replace", "verbs": [...] }`. "replace" with an empty list uses the defaults.
- **Done line:** the transcript line `{"type":"system","subtype":"turn_duration","durationMs":…, "uuid":…}`. Claude Code renders it as `doneWords[(hash(uuid) >>> 0) % 8] + " for " + duration`, where `hash` is `h = (h << 5) - h + charCode | 0` over the uuid.
- **To-dos:** current Claude Code keeps them in `~/.claude/tasks/<session id>/<n>.json` (`subject`, `activeForm`, `status`). Older versions used the `TodoWrite` tool in the transcript. Claude Code shows the first item that is neither "pending" nor "completed", using its `activeForm`, else its `subject`.

## Steps

| # | File | What |
|---|---|---|
| 1 | [01-word-list.md](01-word-list.md) | `ClaudeWords`: find Claude Code, extract and cache both lists, apply `spinnerVerbs`, fall back to our 28 |
| 2 | [02-turn-word-and-todos.md](02-turn-word-and-todos.md) | One word per turn per session; the to-do wording when one is in progress |
| 3 | [03-done-line.md](03-done-line.md) | "Cooked for 1m 32s" from the transcript's `turn_duration` |
| 4 | [04-layout-tests-verification.md](04-layout-tests-verification.md) | Long words on the Touch Bar, desktop and panel; tests; live check |

## Files

| File | Change |
|---|---|
| `Sources/ClaudeWords.swift` | **new**: locate, extract, validate, cache, `spinnerVerbs`, done-word hash |
| `Sources/App.swift` | `StatusModel.scene()`: per-turn word, to-do wording, done line; `SpinnerVerbs` kept as the fallback list |
| `Sources/Details.swift` | `TranscriptReader`: remember the last `turn_duration` and the last `TodoWrite` list |
| `Sources/Mascot.swift` | Touch Bar title column: sized from the real list, capped, long titles truncated |
| `tests/main.swift`, `tests/fixtures/` | New checks (step 4) |
| `README.md` | One short paragraph: same words as Claude Code, picked the same way |

Estimated size: about 250–300 lines of Swift plus tests.

## Not changing

- The moods, animations, "Needs you" and Ready text.
- The hooks: nothing new is needed from Claude Code.
- No copy of Claude Code's word list goes into the repo. The tests use a small made-up sample file.
