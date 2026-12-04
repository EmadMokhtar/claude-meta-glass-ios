# 0007. Register Meta's plugin in the project settings

- Date: 2026-12-04
- Status: Accepted

## Context

The plan says to install Meta's `mwdat-ios` Claude Code plugin before work on the glasses toolkit.
A step that each person must remember is easy to miss.

## Decision

We will register the plugin's marketplace and enable the plugin in `.claude/settings.json`.
The plugin itself is installed once with `claude plugin install mwdat-ios@mwdat-ios-marketplace --scope project`.

## Consequences

- Every Claude Code session in this repository offers the plugin that the plan requires.
- The project settings point to a third-party marketplace. Claude Code asks to trust the folder first.
