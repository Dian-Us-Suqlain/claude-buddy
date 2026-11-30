# Test report: spinner verbs
2026-12-01 · `dda4fce` on `main`, re-tested together with the CPU fix

The full run, with its output, is in [`../cpu-usage/test-report.md`](../cpu-usage/test-report.md).

- `./tests/run.sh`: PASS, 202 checks with the spinner-verbs checks among them (word list read across piece
  boundaries, escapes, rejects, `spinnerVerbs` append and replace, versions, done word, durations, to-dos,
  transcript), and the live check against this Mac's Claude Code.
- Live launch: the app read **187 words from Claude Code 2.1.333**.
- Found before it was pushed: the checks ran out of memory (28 GB, then killed) because
  `ClaudeWords.extract` never moved on when a piece was 4 KB or smaller. This was fixed in `dda4fce` (the overlap
  stays under half a piece, and each piece is freed before the next). The app itself reads 8 MB pieces, so it
  was never affected.
