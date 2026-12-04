# 0024. The transcriber uses the shared audio engine, hearing no speech is not an error, sentences of only symbols are skipped, and the speaker bookkeeping is tested

- Date: 2026-12-04
- Status: Accepted

## Context

"Audio session" in `docs/PLAN.md` says: record with an `AVAudioEngine` tap on the input node, send the buffers to the
recogniser, and play the cue sounds through the same engine, so they use the same route. Milestone 2 built that one engine
as `AudioEngineController` in `CMGAudio`. The transcriber of Milestone 3 lives in `CMGSpeech`, so it needs that engine.

Three more questions came up while the system transcriber and speaker were written:

- `SFSpeechRecognizer` reports an error when it hears no speech. The public `SFErrors.h` has no code for it. The error table
  in the doc comment of `SFSpeechRecognitionTask.error` (`SFSpeechRecognitionTask.h` of the iOS 27.2 SDK, and Apple's
  documentation page of that property) lists domain `kAFAssistantErrorDomain`, code 1110: "Failed to recognize any speech."
- The sentence chunker (ADR 0018) passes on a sentence of only symbols, such as `------------`. The synthesiser would read
  it out or say nothing.
- The plan says the transcriber and the speaker get no unit tests, because they need a real recogniser and a real voice.
  But the speaker must keep the `Speaker` contract in `CMGCore`: after `stopNow()`, a late callback of a stopped sentence
  must never end a later wait or report a start. That logic can break without a microphone or a voice.

## Decision

We will feed the recogniser from an input tap of the shared `AudioEngineController`. The controller gets
`startInputTap(_:)` and `stopInputTap()`; `stop()` also removes the tap. So `CMGSpeech` depends on `CMGAudio`.
The tap uses the input's own format (format nil) and asks for 1 024 frames per buffer, as in Apple's speech sample.

We will end the transcript stream normally on the "no speech" error (`kAFAssistantErrorDomain`, code 1110). The coordinator
then plays the end cue and ends the turn, as after its own no-speech timer (ADR 0020). Every other error makes the stream throw,
and the coordinator speaks the transcriber failure. An error that arrives after `cancel()` is ignored: `cancel()` finishes the
stream first.

We will skip a sentence with no letter and no digit, in any script (ruling R11). It is not spoken, and a wait does not count it.

We will keep the speaker's bookkeeping in a pure type, `SpeakerBookkeeping`, with no Apple speech type in its API, and test it
in a new test target, `CMGSpeechTests` (ruling R27). It holds the pending sentences by ID, a generation number that
`stopNow()` raises, and the waits. A callback counts only for a sentence of the current generation that has not ended.
The tests also cover the R11 rule and the error mapping. The thin wrappers around the real synthesiser and recogniser
stay without unit tests, as the plan says.

## Consequences

- The cues and the recogniser always hear and play on one route, and one engine claims the input.
- `CMGSpeech` cannot be built without `CMGAudio`. The package layers still point one way: `CMGAudio` does not know `CMGSpeech`.
- When iOS stops the engine during listening, because the route changed, the next step builds a new engine without the tap.
  The recogniser then hears nothing more, and the coordinator's timers end the question. The retry rule of ADR 0017
  is not applied to the tap.
- The "no speech" code is not in a public header of constants, only in Apple's documentation table. If a later iOS changes it,
  the user hears the transcriber failure sentence instead of the end cue. That is visible, not silent.
- A sentence of only symbols is never spoken. If a real answer needs one, for example a lone emoji, it is lost.
- We did not choose these alternatives:
  - A second `AVAudioEngine` in the transcriber. Two engines on one session can disagree on the route and the format,
    and the plan wants one engine.
  - An audio source protocol in `CMGCore`, between the engine and the transcriber. There is only one source, so it would add
    a layer without a second user.
  - Treating "no speech" as a failure. The user said nothing, which is not an error: the end cue is the right answer.
