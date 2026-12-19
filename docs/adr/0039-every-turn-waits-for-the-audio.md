# 0039. Every turn waits up to 5 seconds for the audio, also on demand

- Date: 2026-12-19
- Status: Accepted

## Context

Siri starts the App Intent before it gives the audio back. iOS then refuses our session for a moment. With armed mode on, a turn
tried 10 times for this reason ([ADR 0036](0036-interruptions-and-lost-routes-in-milestone-4.md), point 8). On demand, a turn tried only once. So
"Hey Siri, talk to Claude Meta Glass" with armed mode off could end at once with an audio error, and the user heard nothing. The
review of pull request 3 found this.

## Decision

We will give every turn the same attempts: 10 attempts, one every 0.5 seconds, for each trigger and with armed mode on or off.
A press of the talk button during the wait ends the turn with no failure.

## Consequences

- A question that Siri starts works with armed mode on and off, when Siri gives the audio back within about 5 seconds. **VERIFY**
  on the phone how long Siri needs.
- When iOS refuses for a real reason, for example during a phone call, the failure appears on the screen after about 5 seconds and not
  at once. The button says "Stop" during that time.
- We did not choose these alternatives:
  - The attempts only for the App Intent. The session would need to know which trigger started the turn, and the only gain is a
    faster error for the button.
  - Wait for the end of the interruption. On demand the app has no active session, so iOS sends it no interruption event.
