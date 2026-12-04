# 0022. The trigger does nothing while thinking

- Date: 2026-12-04
- Status: Accepted

## Context

The "Turn state machine" table in `docs/PLAN.md` says what the trigger (the talk button) does in three states:
in idle it starts a turn, while listening it cancels the turn, and while speaking it stops the voice and listens again
(barge-in, the user interrupts the answer). The table has no row for the trigger while thinking: the question is sent,
and the app waits for the first complete sentence of the answer. Nothing plays in that state.

The same state also holds the error sentence: when the answer fails while thinking, the app speaks one short error
sentence and then goes back to idle ("thinking or speaking + error" in the table).

## Decision

We will ignore the trigger while the state is thinking. The question stays sent, and the answer is spoken when its first
sentence arrives. From then on the state is speaking, and a press is barge-in.

This also covers the error sentence after a failure while thinking: the state is still thinking, so the sentence plays to
its end, and the turn ends. After a failure while speaking, the state is still speaking, so a press stops the error
sentence at once. The turn still ends in idle, as the error row says, and does not listen again.

## Consequences

- A press by mistake right after the question does not lose the answer.
- The user cannot stop a slow answer before its first sentence. The wait ends with the first sentence, or with the
  gateway's timeout and its error sentence.
- `TurnCoordinator.trigger()` has one case that does nothing (thinking, and capturing, which comes in Milestone 6).
- We did not choose these alternatives:
  - Cancel the turn, as while listening. A second press that was meant for barge-in, but comes a moment too early,
    would end the conversation.
  - Cancel the request and listen again, as barge-in. The user hears nothing of the answer they waited for,
    and the table does not ask for it.
