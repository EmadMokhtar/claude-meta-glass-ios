# 0011. Play the three cues around the record-and-play-back test

- Date: 2026-12-04
- Status: Accepted

## Context

Milestone 2 asks for the three cue sounds and for a test that records 5 seconds and plays them back.
Both must be checked on the glasses.

## Decision

We will play the start cue before the recording, the confirm cue after it, and the end cue after the playback.
One button runs the whole sequence.

## Consequences

- One test checks all three cues and the recording on the real route, with no extra buttons.
- The recording may catch the end of the start cue. That does not matter for this test.
