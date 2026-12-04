# 0008. Add the TurnState type in Milestone 0

- Date: 2026-12-04
- Status: Accepted

## Context

Milestone 0 asks for one passing unit test. A test that checks nothing from the plan proves only that the test target runs.

## Decision

We will add the `TurnState` enum to `CMGCore` in Milestone 0, with the five states of the plan's turn state machine,
and test it.

## Consequences

- The first test checks something from the plan.
- `TurnState` exists before `TurnCoordinator` (Milestone 3) uses it.
