# 0010. Make the cue sounds in code

- Date: 2026-12-04
- Status: Accepted

## Context

The plan asks for three cue sounds (start, confirm, end) played through the same engine as the recording.
It does not say where the sounds come from.

## Decision

We will make the cues in code as short sine tones (`CueTone` in `CMGAudio`): a rising pair of notes for start,
one short high note for confirm, a falling pair for end. Each segment fades in and out over 5 ms.

## Consequences

- No sound files to ship or license, and the tones are unit-tested (length, level, silent start and end).
- The fade stops the clicks that a hard start or stop of a sine wave makes.
- Simple beeps may sound plain. A later change can replace them with sound files behind the same `CuePlaying` protocol.
