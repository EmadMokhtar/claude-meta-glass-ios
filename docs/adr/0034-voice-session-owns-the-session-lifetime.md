# 0034. VoiceSession owns the lifetime of the audio session for voice

- Date: 2026-12-19
- Status: Accepted

## Context

In Milestone 3 `TurnCoordinator` activates the audio session when a turn starts, and stops the engine and deactivates the
session when the turn ends. The "Audio session" section of `docs/PLAN.md` has two lifetime modes: on demand (active only during
a turn) and armed (active also between turns). Milestone 4 adds the armed mode. Then the end of a turn no longer always means
the end of the session, and the session can change while no turn runs, for example after a phone call.

`TurnCoordinator` is already the largest file of the app. It knows the states of a conversation.

## Decision

We will move the lifetime of the session into a new class, `VoiceSession`, in `CMGCore`.

1. The coordinator asks it to claim the audio, to begin a turn and to end a turn. It does not call the audio session or stop
   the engine itself.
2. `VoiceSession` also takes and gives back the audio for voice ([ADR 0033](0033-audio-ownership-guard.md)), because it knows
   when the session is really released.
3. The engine gets its own protocol, `EngineKeeping`. `CuePlaying` loses `stop()`, which only the coordinator used.

This step changes no behaviour. The armed mode comes in its own decision.

## Consequences

- The coordinator keeps the rules of a conversation, and `VoiceSession` has the rules of the session. Each has its own tests.
- The tests of the coordinator use the real `VoiceSession` with fakes below it, so they still check the order of all calls.
- The coordinator must call `cancelTurn()` when a turn stops before the session started. A forgotten call would keep the audio
  check off. Two tests cover it.
- We did not choose these alternatives:
  - Armed mode inside `TurnCoordinator`. Every method that ends a turn would need to know both modes.
  - A protocol with two classes, one per mode. The user can change the mode while a turn runs, so the mode is a state of one
    object and not a choice at its creation.
