# 0014. Stop the audio engine before the session is deactivated

- Date: 2026-12-04
- Status: Accepted

## Context

iOS refuses to deactivate an audio session while audio input or output still runs. The error is easy to miss,
and the session then stays active, which keeps other apps' music in call quality.

## Decision

We will give the `AudioLoopback` protocol a `stop()` step. `AudioCheck` calls it after every test, also after a
failure, and before it deactivates the session. `stop()` also throws the engine away, so the next test builds a new
one for the route of that time.

## Consequences

- Deactivation does not fail because of a running engine.
- A new engine per test reads the current input format, so a route change between tests does not break playback.
