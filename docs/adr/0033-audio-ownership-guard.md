# 0033. One owner of the audio, also for triggers that skip the button

- Date: 2026-12-19
- Status: Accepted

## Context

The audio check and a voice turn cannot use the audio session and the microphone input at the same time.
[ADR 0028](0028-input-bus-ownership.md) keeps them apart in two places: the input bus has one owner, and the Home screen
turns off the button of the other one. Its "Consequences" say that this is not enough for Milestone 4. A trigger that does not
use the talk button, such as an App Intent or a tap on the glasses, skips the Home screen. It could start a turn while the
user holds the session for the audio check. At its end the turn would release that session, and the audio check would still
show it as held.

## Decision

We will add `AudioOwnership` to `CMGCore`: a small object that says who uses the audio, the audio check or voice.

1. The app has one `AudioOwnership`. The audio check and the turn coordinator get the same one.
2. The audio check takes the audio before a test and before it holds the session. It gives it back when no test runs and the
   session is not held, also after an interruption. When iOS does not release the session, the audio check keeps the audio.
3. The coordinator takes the audio when a trigger starts a turn, before the state changes. It gives it back after the turn has
   released the session.
4. When the other one has the audio, a test or a hold does nothing, and a trigger starts no turn. `trigger(from:)` returns
   `audioInUse`, so the caller can tell the user why.
5. The rules of ADR 0028 stay. The Home screen still turns the buttons off, so the user sees the reason before a press.

## Consequences

- Every trigger meets the same rule, because the rule is in the coordinator and not in a view.
- The rule has tests that need no audio hardware.
- There are two guards. `InputBusTap` protects one tap inside the engine from a crash. `AudioOwnership` protects the whole
  use of the session, from before the activation until after the release.
- We did not choose these alternatives:
  - The coordinator asks the audio check, and the audio check asks the coordinator. Each would need the other one at its
    creation, and every new user of the audio would add two more questions.
  - Only the guard of the input bus. The turn would start, fail in the recogniser, and still release the session at its end.
  - Let a trigger stop the audio check and start a turn. The audio check is a test that the user started by hand, with the
    phone in the hand. A trigger at that moment is more likely a mistake.
