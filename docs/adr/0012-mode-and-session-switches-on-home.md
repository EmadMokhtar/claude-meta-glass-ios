# 0012. Add a mode switch and a session switch to the Home screen

- Date: 2026-12-04
- Status: Accepted

## Context

Milestone 2 asks to write down which audio mode sounds better, `.default` or `.voiceChat`, so the user needs a way
to change the mode. It also asks that the route status changes when the glasses are folded. In the plan's
"on demand" lifetime the session is active only during a test, so a fold between tests may not show.

## Decision

We will add two controls to the Home screen: a segmented switch for the mode, and a switch "Keep the audio session
active". A held session stays active until the switch is turned off. A mode change applies to a held session at once.

## Consequences

- The user can compare the modes and watch the route change, without new builds.
- These controls are for testing. Milestone 3 may move them to the Settings screen.
