# 0032. The trigger does nothing while thinking, but it stops an error sentence

- Date: 2026-12-05
- Status: Accepted

## Context

[ADR 0022](0022-trigger-while-thinking.md) decided that the trigger (the talk button) does nothing while the state is
thinking: the question is sent, and the app waits for the first complete sentence of the answer. It also decided that
the error sentence after a failure while thinking plays in the thinking state, so it plays to its end.

The code review of pull request 2 found a problem with the second part. Before the error sentence, the coordinator
called `speaker.stopNow()` and then queued the sentence at once. On iOS, a sentence queued right after
`stopSpeaking(at: .immediate)` may be dropped with no end callback (the README has a VERIFY step for it). Then
`waitUntilFinished()` never returns. The state stays thinking, the button is off, and only an interruption or a lost
route ends the turn. The user cannot recover.

## Decision

We will keep the first part of ADR 0022: while the app waits for the answer and nothing plays, the trigger does nothing.

We will change the error sentence after a failure while thinking:

1. The coordinator does not stop the speaker before that sentence, because nothing of the answer was queued.
2. The state moves to speaking while the error sentence plays. So the button shows Interrupt, and a press stops the
   sentence at once, as it already does for an error sentence after a failure while speaking.
3. The press only stops the sentence. The turn still ends in idle with the failure, as the error row of the
   "Turn state machine" table in `docs/PLAN.md` says. It does not listen again.

## Consequences

- A sentence that iOS drops no longer locks the app: the user can press the button to end the turn.
- The speaker is stopped only when an answer was queued, so the stop-then-queue order that may lose the sentence happens
  only after a failure while speaking. That case could already be stopped with the button.
- For the length of the error sentence the state says speaking, although no answer plays. The times of the turn do not
  change, because the coordinator counts a first sound only while it reads the answer.
- A wait for a sentence that iOS dropped still has no time limit. The user must press the button. A time limit
  (a watchdog) can come later if the hardware check shows that iOS drops sentences.
- We did not choose these alternatives:
  - Keep the thinking state and let the trigger stop an error sentence in it. Then the thinking state has two meanings,
    and the button shows "Thinking…" while a sentence plays.
  - Only remove the stop before the error sentence. That removes the likely cause, but a dropped sentence would still
    lock the app with the button off.
