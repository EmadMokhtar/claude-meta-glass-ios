# 0003. Use the short prefix CMG for Swift modules

- Date: 2026-12-04
- Status: Accepted

## Context

The plan names the package `LookoutKit` and its modules `LookoutCore`, `LookoutAudio` and so on.
With the new project name, the full form would be `ClaudeMetaGlassCore`, which is long in every import line.

## Decision

We will use the prefix `CMG`: the package is `CMGKit`, and the modules are `CMGCore`, `CMGAudio`, `CMGSpeech`,
`CMGGateway`, `CMGTriggers` and `CMGGlasses`. The app target keeps the full name `ClaudeMetaGlass`.

## Consequences

- Import lines and type names stay short.
- `CMG` means nothing to a new reader. The name mapping and the README explain it.
