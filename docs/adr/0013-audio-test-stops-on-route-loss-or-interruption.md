# 0013. Stop the audio test when the device goes away or a call starts

- Date: 2026-12-04
- Status: Accepted

## Context

The plan puts full handling of interruptions and route changes in Milestone 4.
In Milestone 2, folding the glasses or a phone call during the test could leave the playback waiting forever.

## Decision

We will stop the running test when the route changes with the reason "old device unavailable", or when an
interruption begins. The Home screen then says why the test stopped. A new device being connected does not stop it.

## Consequences

- The test can never hang on a lost route, and the tests cover both cases.
- Milestone 4 still owns the full rules, for example what to do when an interruption ends.
