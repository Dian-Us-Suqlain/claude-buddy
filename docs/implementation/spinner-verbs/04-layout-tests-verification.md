# Step 4: Long words, tests and verification

## 4a. Long words

The longest words are about 18 letters ("Whatchamacalliting…", "Flibbertigibbeting…"), and to-do wording can be longer still.

- **Touch Bar** (`Mascot.swift`, `Renderer.workingTitleWidth`): today the title column is as wide as the widest of our 28 words, so the subtitle never jumps. It becomes the width of the widest word in `ClaudeWords.working`, **capped at 130 pt**, and recomputed when the list changes. Titles wider than the column, mostly to-dos, are truncated with "…".
- **Desktop status text:** the pill already grows up to the window's width (230 pt at Medium) and truncates. No change.
- **Pop-out header and menu status line:** both truncate already. No change.

## 4b. Automated checks (`tests/main.swift`, run by `tests/run.sh`)

| Check | How |
|---|---|
| Extraction | A small made-up fixture (`tests/fixtures/fake-claude.bin`): random bytes with `["Accomplishing","Actioning",…]` and `["Baked",…,"Saut\xE9ed",…]` placed across an 8 MB chunk boundary. Both lists are found; `Saut\xE9ed` becomes "Sautéed" |
| Validation | Fixtures with a truncated array, a 2-word array, or a 300-character entry are rejected, and the fallback list is used |
| `spinnerVerbs` | append, replace, replace with an empty list, missing, malformed: each gives the list the spec describes |
| Version order | `2.1.99` < `2.1.332` < `2.10.0` |
| Done word | The hash against values worked out independently with the JavaScript formula for 5 sample uuids (pinned in the test), and the index stays within range |
| Duration text | 12 s, 92 s, 3 840 s → "12s", "1m 32s", "1h 4m" |
| One word per turn | Same `workStart`: same word across 100 scene calls. New `workStart`: a new pick. Two sessions keep separate words |
| To-do | A temp `tasks/<id>/` folder: in-progress item → its `activeForm`; no `activeForm` → `subject`; all pending or completed → the random word |
| Transcript | A sample transcript with `TodoWrite` and `turn_duration` lines: the reader returns the latest of each, and skips sidechain lines |
| Live list | If Claude Code is installed (it is on this Mac), extraction from the real program gives ≥ 100 working words including "Actioning", and the 8 done words. Reported as skipped where Claude Code isn't installed |

## 4c. Live check on this Mac (by me, before hand-over)

- Start the app. The log line says "Claude Code 2.1.332: 187 words".
- During a real turn, the status file and the app agree. The word stays the same for the whole turn and changes on the next prompt.
- After a turn ends, compare the mascot's "Cooked for …" with the line Claude Code printed in the Terminal for that turn. **They must be identical.** Checked on at least 3 turns.
- CPU unchanged at idle (the list is read once, in the background). Measure the one-off extraction time.

## 4d. Then

`review-feature`, fix what it finds, run `tests/run.sh` again. Hand-over: what to try, starting with comparing "Cooked for…" with the Terminal.
