# Spec: Claude Code's own working words on the mascot

Status: **approved 2026-12-01**, with the recommendations:
- word list: option C (read from Claude Code, our 28 words as fallback);
- to-do wording shown like Claude Code;
- the "done" line as Claude Code's "Cooked for 1m 2s";
- several sessions: the word of the session the mascot is about.

Date: 2026-12-01

## 1. The problem

While Claude works, Claude Code shows a playful word with its spinner ("Actioning…", "Brewing…", "Whatchamacalliting…"), and when it finishes a line such as "Cooked for 1m 2s". You want the mascot to show the same words.

Today Claude Buddy doesn't. It has its own list of 28 lookalike words (`SpinnerVerbs` in `Sources/App.swift`) and changes the word every 3.2 seconds. Claude Code uses a different, much longer list and changes the word on a different rhythm, so the two rarely agree.

## 2. What Claude Code actually does

Found by reading the installed Claude Code (version 2.1.332, `~/.local/share/claude/versions/2.1.332`):

| What | How Claude Code does it | Evidence |
|---|---|---|
| **Working words** | A built-in list of **187** words: "Accomplishing", "Actioning", "Actualizing", "Architecting", "Baking", "Beaming", "Beboppin'", … "Whatchamacalliting". All end in "-ing" except "Beboppin'" | `var b=["Accomplishing","Actioning",…]` next to the settings code |
| **Your own words** | The `spinnerVerbs` setting in `settings.json`: `{ "mode": "append" \| "replace", "verbs": [...] }`. "append" adds to the list; "replace" uses only yours (an empty list falls back to the built-in one) | `function rao(){let o=Rt().spinnerVerbs; … if(o.mode==="replace")return o.verbs.length>0?o.verbs:b; return[...b,...o.verbs]}` |
| **When the word changes** | **One random word per turn.** It is picked when the spinner appears and when a new request starts, then kept until the turn ends. It does not rotate every few seconds | `useState(()=>zZ(rao())??"Working")`, `zZ(e){return e[Math.floor(random()*e.length)]}`, and the state reset that sets `defaultVerb:zZ(rao())` |
| **To-do items win** | When Claude has a to-do item in progress, the spinner shows that item's wording ("Running the tests") instead of the random word | `we=…find(E=>E.status!=="pending"&&E.status!=="completed")`, `[we.activeForm, we.subject]` used before the verb |
| **Fallback** | "Working" | `??"Working"` |
| **"Done" words** | A separate list: Baked, Brewed, Churned, Cogitated, Cooked, Crunched, Sautéed, Worked, shown as "Cooked for 1m 2s". **Not random:** the word comes from a hash of the reply's ID, so the same reply always gets the same word | `rM=["Baked",…,"Worked"]`, `nM(d){return rM[(Yle(d)>>>0)%rM.length]}`, `Yle` = the standard `h = h*31 + char` string hash, `d` = the reply's `uuid` |

### What the mascot can see

Claude Buddy only sees what Claude Code writes down:

| Source | Has the word on screen? |
|---|---|
| Hooks (what Claude is doing, which tool) | No |
| Status line data (21 fields: model, context, usage, …) | No |
| Session transcripts (`~/.claude/projects/…/*.jsonl`) | No word, **but** they have each reply's `uuid` and the to-do list (with `activeForm` and `status`) |

## 3. What is and isn't possible

| Goal | Possible? | Why |
|---|---|---|
| The same **list** of words | **Yes** | Read it from the installed Claude Code, or keep our own copy |
| Your **`spinnerVerbs`** words | **Yes** | Same settings file, same rule |
| The same **rhythm** (one word per turn) | **Yes** | The hook already tells us when a turn starts |
| The **exact working word** on screen right now | **No** | Claude Code picks it at random inside its own process and never writes it anywhere. Matching it would mean reading text off the Terminal window: fragile, needs extra permissions, and impossible for the Claude app |
| The **to-do wording** when one is in progress | **Yes, exactly** | It's in the transcript |
| The exact **"done" word** ("Cooked for 1m 2s") | **Yes, exactly** | Same hash of the same reply ID, both of which we have |

So the result: **the same words chosen the same way**, an **exact** match for to-do items and for the "done" line, and an occasionally different random word mid-turn (each side rolls its own dice).

## 4. Options for getting the word list

### A. Read it from the installed Claude Code when the app starts (recommended)

Find Claude Code (`~/.local/bin/claude` → `~/.local/share/claude/versions/<newest>`, plus the npm and Homebrew locations and the Claude app's own copy; the exact locations of the last three are confirmed in the plan), and pull out the list that starts with `"Accomplishing","Actioning"`. Re-read when Claude Code's version changes.

- **Pros:** always matches the Claude Code you actually run, including new words in future versions. Anthropic's list isn't copied into your public repo.
- **Cons:** depends on how Claude Code is packaged. If a future version changes that, reading fails. Mitigated by a fallback (see risks).

### B. Copy the list into Claude Buddy

- **Pros:** simple and predictable.
- **Cons:** goes stale when Claude Code changes its words. It also puts Anthropic's word list in your public repo; it's a short list of words, but it's their text, and A avoids the question.

### C. A and B together

Read it live (A); if that fails, use a small built-in list (the current 28 words, which are ours).

**Recommendation: C.** Live list when possible, our own 28 words as the fallback, and `spinnerVerbs` applied on top either way.

## 5. Proposed behaviour

1. **Working word:** when a turn starts (the hook's "working" with a new start time), pick one random word from Claude Code's list (with your `spinnerVerbs`), and keep it for the whole turn. Each running session gets its own word.
2. **To-do item in progress:** show its wording instead (for example "Running the tests"), exactly as Claude Code does.
3. **Done:** show Claude Code's line: "Cooked for 1m 2s", using the same word Claude Code chose for that reply.
4. **Where:** the desktop mascot's status text, the menu bar menu's status line, the pop-out panel header, and the Touch Bar.
5. **Long words:** some are long ("Whatchamacalliting", "Flibbertigibbeting", 18 letters). The desktop text and panel already fit them. On the Touch Bar the title column is sized to the longest word, so the layout is re-measured from the actual list rather than the fixed 28 words.

Nothing else changes: the moods, the animations and the "Needs you" state stay as they are.

## 6. Risks

| Risk | Likelihood | Mitigation |
|---|---|---|
| A future Claude Code version packages the list differently, so reading fails | Medium (over months) | Fall back to our 28 words; a check in `tests/run.sh` reports which list is in use |
| Reading the Claude Code program (about 200 MB) is slow | Low | Do it once per Claude Code version, off the main thread, and remember the result |
| The "done" hash or wording changes in a future version | Low to medium | Same fallback: "Done!" as today |
| Reading to-do items from large transcripts costs time | Low | The app already reads transcripts incrementally for Details. Reuse that |
| Mid-turn word differs from the Terminal's | Certain, by design | Explained in the README: same words, picked the same way, but each rolls its own |

## 7. Feasibility

Feasible and modest:
- A small `ClaudeWords` reader: find Claude Code, extract and cache the list, apply `spinnerVerbs`.
- A per-turn pick in the status model.
- To-do and done-word reading added to the existing transcript reader.
- Text layout re-measured.
- Tests for: extracting from a sample file, `spinnerVerbs` append and replace, the done-word hash against known examples, and the fallback.

About 200–300 lines of Swift. No new permissions, no network.

## 8. Open questions for you

1. **Option C** (live list, our 28 words as fallback)? Or A or B?
2. **To-do wording:** show it like Claude Code does, or always the playful word?
3. **"Done" line:** switch from "Done! · Finished in 1m 2s" to Claude Code's "Cooked for 1m 2s"?
4. **Several sessions at once:** show the word of the session the mascot is about (the most recent one, as today)?
