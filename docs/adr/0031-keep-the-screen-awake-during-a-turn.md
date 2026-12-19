# 0031. Keep the screen awake during a turn

- Date: 2026-12-05
- Status: Accepted

## Context

A turn of Milestone 3 holds the audio session, the microphone input, the speech recogniser, the voice and a network
request. The app has no `UIBackgroundModes` key. When the screen locks, iOS moves the app to the background and suspends
it, so the recogniser and the voice stop and the turn breaks in the middle.

The user wears the glasses and talks. Nobody touches the phone during a turn, so the Auto-Lock time of the phone keeps
running. An answer and a follow-up question can take longer than a short Auto-Lock time, for example 30 seconds. The
Milestone 3 hardware check runs many turns in a row, and a lock in the middle of one would look like a bug of the app.

The "Info.plist and capabilities" table in `docs/PLAN.md` lists `UIBackgroundModes` with `audio` for the voice phase.
The plan's Milestone 4 builds "armed mode with the `audio` background mode", for use with the phone in a pocket.

## Decision

We will keep the screen awake while a turn runs. The Home screen sets `UIApplication.shared.isIdleTimerDisabled` to
`TurnCoordinator.isBusy`, with `.onChange(of: coordinator.isBusy, initial: true)`. When the turn ends, the value goes back
to false, and the phone locks again as its Auto-Lock setting says.

We will not add `UIBackgroundModes` in Milestone 3. The README asks the tester to set Auto-Lock to 5 minutes or Never
before the hardware check, and not to lock the phone during a turn.

## Consequences

- Auto-Lock cannot cut a turn any more. A press on the side button still locks the phone and still breaks the turn.
  Use with a locked phone comes in Milestone 4.
- The screen stays on for the length of a turn, which costs battery. Every turn ends by itself: listening ends after
  6 seconds with no speech or 30 seconds of speech, the request gives up after 20 seconds without a byte
  ([ADR 0026](0026-gateway-stream-failure-rules.md)), and the gateway ends a slow call to Claude. So the screen does not
  stay on for ever. In idle the value is false, and the app costs no extra battery.
- The Home screen sets the value, because it is the only place where a turn starts in Milestone 3. A trigger of
  Milestone 4 that starts a turn without the Home screen must decide again how the turn survives a locked phone.
- We did not choose these alternatives:
  - `UIBackgroundModes` with `audio`, as the plan lists for the voice phase. It belongs to armed mode in Milestone 4,
    together with the rules for a turn in the background, for interruptions there, and for triggers with a locked phone.
    Adding the key now would start that work without its rules and without its hardware tests.
  - Keep the screen awake while the app is open. It costs battery also in idle, when nothing needs it.
  - Only a note in the README to set Auto-Lock to Never. Every user would have to change a phone setting, and the phone
    would then stay unlocked when it is put away.
