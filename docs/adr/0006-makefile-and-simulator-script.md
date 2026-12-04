# 0006. Add a Makefile and a simulator script

- Date: 2026-12-04
- Status: Accepted

## Context

The plan asks that Claude Code can build and test from the command line with `xcodebuild`.
The `xcodebuild` lines are long, and a fixed simulator name breaks when Xcode ships other simulators.

## Decision

We will add a `Makefile` with one target per step (`generate`, `build`, `test`, `test-kit`, `open`, `clean`)
and `scripts/simulator-id.sh`, which picks the first available iPhone simulator.

## Consequences

- One short command for each step, for people and for Claude Code.
- The test destination follows the installed simulators. `DESTINATION` can override it.
- We did not choose `just`, which the gateway uses, because `make` is already on every Mac with Xcode.
