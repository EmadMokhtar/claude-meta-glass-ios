# 0028. One owner at a time for the microphone input of the audio engine

- Date: 2026-12-04
- Status: Accepted

## Context

The app has one `AVAudioEngine`, in `AudioEngineController` ([ADR 0024](0024-shared-engine-no-speech-symbol-sentences-speaker-bookkeeping.md)).
Two things read the microphone through a tap (a hook that gets a copy of the audio buffers) on input bus 0 of that engine:

- the record step of the audio check, `record(for:)`, from Milestone 2, and
- the speech recogniser of a voice turn, `startInputTap(_:)`, from Milestone 3.

A second tap on a bus that has a tap already raises an Objective-C exception. Swift cannot catch it, so the app crashes.
The user can reach both from the Home screen: the Talk button and the audio check.

## Decision

We will let one owner hold the tap on input bus 0 at a time.

1. `InputBusTap` (in `CMGAudio`) records who holds the bus: the recording, the recognition, or nobody.
   `AudioEngineController` claims the bus before it installs a tap, and releases it after it removes the tap.
2. The second caller gets `AudioEngineError.inputInUse` instead of a crash. The text is "The microphone is already in use by
   the audio check or by a voice turn. Wait until it has finished." The claim happens before the engine is touched,
   so a refused call changes nothing.
3. The recogniser may start again while it holds the bus, because `startInputTap(_:)` removes its own old tap first.
   A recording never shares the bus, so a second recording is refused too.
4. `stopInputTap()` removes only the tap of the recogniser. It never removes the tap of a running recording.
5. The user interface keeps the two apart as well. The Talk button is off while the audio check runs. It is also off while the
   user holds the audio session with "Keep the audio session active", because a turn releases the audio session at its end,
   and the audio check would still show it as held. The audio check is off while a turn runs.

## Consequences

- A second tap cannot crash the app. The error shows on the screen of the audio check. In a turn, the transcriber fails
  and the app speaks the general error sentence.
- The bus has an owner, and not a plain yes-or-no flag, so `stopInputTap()`, which the transcriber calls on every cancel,
  cannot remove the tap of a recording.
- The rule is checked in the controller and in the user interface, but not in the coordinator. In Milestone 3 the Talk
  button is the only way to start a turn. A trigger of Milestone 4 that does not use the button, such as an App Intent or a remote
  command, skips the user interface. It needs a guard in the coordinator, so that it does not start a turn while the audio check
  runs or holds the session.
- The tests cover the claim and release rules and the refused calls. They need no audio hardware, because the claim happens
  before the engine is used. The claim around a running engine needs the phone.
- We did not choose these alternatives:
  - One yes-or-no flag. The recogniser cannot tell its own tap from the tap of a recording, so it could remove the wrong one.
  - Only the user interface rule. Anything that skips the button would crash the app.
  - A second engine for speech recognition. [ADR 0024](0024-shared-engine-no-speech-symbol-sentences-speaker-bookkeeping.md)
    keeps one engine, so that the cues and the recogniser use one route.
  - Catching the exception. Swift cannot catch an Objective-C exception.
