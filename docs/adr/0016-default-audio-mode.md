# 0016. Use the default audio mode

- Date: 2026-12-04
- Status: Accepted

## Context

"Audio session" in the plan says to start with the `.default` mode, then test `.voiceChat`, which adds echo
cancelling, and to keep the one that works better with the glasses microphone. This is a **VERIFY** item of Milestone 2.

The owner ran the Milestone 2 playback test three times in each mode, on Ray-Ban Meta Wayfarer glasses
(model RW4012, Gen 2, firmware 130.2):

- `.default` played the recording back fully 3 of 3 times.
- `.voiceChat` played it back fully once, once with the first half cut off, and once with no sound.

Apple's SDK header for `.voiceChat` says that echo cancelling and gain control load only when the audio engine has
voice processing turned on. The app does not turn it on, so this test ran `.voiceChat` without those features.
Other modes that suit recording, such as `.measurement`, and the iOS 26 option `bluetoothHighQualityRecording`
were not tested.

## Decision

We will use `.default` as the audio session mode. `AudioCheck` already starts with it.
The mode switch stays on the Home screen for tests.

## Consequences

- The voice loop in Milestone 3 starts from the mode that played back reliably on the owner's glasses.
- The test compared playback, not speech recognition. Milestone 3 measures recognition, and may test
  `.measurement` or `bluetoothHighQualityRecording` then. A change of mode needs a new ADR that supersedes this one.
- We did not choose `.voiceChat`: it failed two of three runs, and a fair test would first need voice processing
  turned on in the engine. Echo cancelling may matter later, when the glasses speak while the microphone listens
  (barge-in in Milestone 3).
