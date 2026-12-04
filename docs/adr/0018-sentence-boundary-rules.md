# 0018. Sentence boundary rules of the chunker, and the chunker lives in CMGCore

- Date: 2026-12-04
- Status: Accepted

## Context

The app speaks the answer one sentence at a time, so the user hears the first sentence while the gateway
still sends the rest. A sentence chunker (the code that cuts streamed text into sentences) decides when
a sentence is complete. "Sentence chunker" in `docs/PLAN.md` says only this: emit at `.`, `?`, `!`, the Arabic
question mark or a line break, when at least 12 characters are collected, and emit the rest when the stream ends.

That rule is not enough on its own. A dot is not always the end of a sentence (`3.5`, `e.g.`).
The text arrives in pieces of any size, so the last character of the text so far is not always final:
a `.` at the end may be the start of `3.5`.

The plan also puts the chunker in `CMGSpeech`, and `CLAUDE.md` lists it there. But the `TurnCoordinator`
(the state machine of a turn) sends the answer text to the chunker, and the coordinator lives in `CMGCore`.
`CMGCore` cannot import `CMGSpeech`: the package layers point the other way. The chunker uses no speech framework.

## Decision

We will put `SentenceChunker` in `CMGCore`, as pure Swift with no Apple audio or speech import.
`CLAUDE.md` and the module comments now list it under `CMGCore`.

We will use these rules:

1. `.`, `?` and `!` end a sentence only when the next character is white space, or when the stream ends.
   So `3.5` never splits, and `?!` ends after the `!`. A mark at the end of the text so far waits for the next piece.
2. A `.` does not end a sentence when the word before it is `e.g.`, `i.e.`, `etc.`, `mr.`, `mrs.`, `ms.`, `dr.`
   or `vs.`, in any letter case. The word is the run of letters and dots before the `.`, so `(e.g.` counts.
   A longer word that only ends like an abbreviation, such as `terms.`, still ends the sentence.
3. The Arabic question mark `؟` and a line break (including `\r\n`) always end a sentence, with no look-ahead.
4. A sentence with fewer than 12 characters (after trimming) is not returned. It joins the next sentence.
   `finish()` returns the rest of the text, however short it is.
5. `*`, `#` and backticks are removed as the text arrives, before rule 1 is applied. So `**Done.** Next` splits after
   `Done.`. Every sentence is trimmed. A sentence is never empty.
6. `append(_:)` returns the sentences that the new piece completed. `finish()` returns what is left, as at most one
   sentence, and resets the chunker so the next turn can use it.

## Consequences

- The coordinator can use the chunker without a dependency on `CMGSpeech`. The chunker is tested on the Mac
  with plain unit tests. The result does not depend on how the stream is cut into pieces.
- A sentence is spoken only after the character after its end mark has arrived. This adds at most one piece of delay.
- The abbreviation list is short on purpose. After `etc.` or `vs.` at the end of a real sentence, the sentence
  continues until the next end mark, and the speaker waits longer. Add words to the list when a real answer shows the need.
- A closing quote or bracket after the end mark (`He said "go."`) hides the end mark, because the next character is
  not white space. The sentence then ends at the next mark. We did not add quote handling: the gateway prompt asks for
  short, spoken sentences with no Markdown, and a late sentence is better than a wrong cut.
- A line break always cuts, so a sentence that the model wraps over two lines is spoken as two parts.
- Only `.`, `?`, `!`, `؟` and line breaks are end marks. Other scripts, such as the full stop `。`, are not handled yet.
- We did not keep the chunker in `CMGSpeech`. That would need a protocol in `CMGCore` for pure text logic with no
  external part to fake.
