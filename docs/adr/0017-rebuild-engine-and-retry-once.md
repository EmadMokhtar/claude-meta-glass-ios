# 0017. Rebuild the audio engine and run the step once more after iOS stops it

- Date: 2026-12-04
- Status: Accepted

## Context

iOS stops an `AVAudioEngine` when the audio route or its format changes, and posts
`AVAudioEngineConfigurationChange`. The app builds its engine on the first cue, right after the session
becomes active. At that moment iOS may still be switching the input to the glasses microphone (8 or 16 kHz
over Bluetooth HFP). The engine then starts with the old format and is stopped a moment later.

Before this change, a stopped engine failed the whole test. The code review of pull request 1 found this.
It may explain part of the `.voiceChat` results in ADR 0016 (one recording cut in half, one silent).

## Decision

We will build a new engine when the old one has stopped, and run the step that was running once more:
a cue plays again, a recording starts again for its full length, a playback starts again.
`retryingOnceIfEngineStopped` holds this rule. A second stop in the same step fails the test,
and a cancelled test is never run again.

The recording player is now connected with the format of the recording itself.
The mixer converts it to the output rate, so a format change between recording and playback
no longer needs an error.

## Consequences

- A route that settles a moment after activation no longer fails the test.
- After a stop during recording, the user must speak again, and the test takes up to 5 seconds longer.
- One retry only, so a route that keeps changing still ends the test with an error instead of looping.
- The `.voiceChat` comparison in ADR 0016 should be run again with this change before it is trusted.
  The decision in ADR 0016 stays, because `.default` worked every time.
- We did not choose to wait for the route to settle after activation: iOS gives no signal for
  "the format is final", so any wait would be a guess.
