# Decisions and differences from the plan

`docs/PLAN.md` is the plan from 2 December 2026. This file lists every place where this repository differs from the plan, with one sentence of reason.

## Name mapping

The plan uses the working name "Lookout". This table shows the names used here.

| Plan name | Name here |
| --- | --- |
| Lookout (the app) | Claude Meta Glass (display name), `ClaudeMetaGlass` (Xcode target) |
| `lookout/` (working folder) | `CMG/`, for example `~/Projects/CMG` |
| `lookout-gateway` | `claude-meta-glass-gateway` |
| `lookout-ios` | `claude-meta-glass-ios` |
| `LookoutKit` | `CMGKit` |
| `LookoutCore` | `CMGCore` |
| `LookoutAudio` | `CMGAudio` |
| `LookoutSpeech` | `CMGSpeech` |
| `LookoutGateway` | `CMGGateway` |
| `LookoutTriggers` | `CMGTriggers` |
| `LookoutGlasses` | `CMGGlasses` |
| `LookoutApp.swift` | `ClaudeMetaGlassApp.swift` |
| `Lookout.entitlements` | `ClaudeMetaGlass.entitlements` |
| `lookout://` (URL scheme) | `claudemetaglass://` |
| "Hey Meta, open the Lookout app" | "Hey Meta, open the Claude Meta Glass app" |

## Differences

Newest at the bottom.

| Date | Difference | Reason |
| --- | --- | --- |
| 2026-12-04 | The project is called "Claude Meta Glass", not "Lookout" (decision D2). | The owner chose this name. |
| 2026-12-04 | Swift module names use the short prefix `CMG` (for example `CMGCore`), not the full project name. | The owner chose short names. |
| 2026-12-04 | A copy of the plan is in `docs/PLAN.md` in each repository, not only in the working folder. | Cloud sessions of Claude Code see only the repository, so the plan must live inside it. |
| 2026-12-04 | The bundle ID and the Apple team ID come from the variables `CMG_BUNDLE_ID` and `CMG_DEVELOPMENT_TEAM` in `Config/Secrets.xcconfig`. | `project.yml` then holds nothing that belongs to one person. |
| 2026-12-04 | A `Makefile` and `scripts/simulator-id.sh` were added. | They give Claude Code one command for each `xcodebuild` step, with no fixed simulator name. |
| 2026-12-04 | `.claude/settings.json` registers the marketplace of Meta's `mwdat-ios` plugin and enables the plugin. | Every Claude Code session in this repository then offers the plugin that the plan requires. |
| 2026-12-04 | `CMGCore` has the `TurnState` type from Milestone 0. | The one unit test of Milestone 0 then checks something from the plan. |
