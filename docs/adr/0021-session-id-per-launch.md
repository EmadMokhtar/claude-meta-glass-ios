# 0021. One session ID per app launch

- Date: 2026-12-04
- Status: Accepted

## Context

The gateway keeps the conversation history, one history for each session ID ("Session history" in `docs/PLAN.md`).
The app keeps no history, only the session ID, and sends it with every question as `session_id`.
A follow-up question works only when it carries the same session ID as the question before it.

The plan does not say when the app makes a new session ID. Milestone 7 lists a spoken command
"new conversation" that resets the session. The gateway forgets a session that was not used for `SESSION_TTL`.

## Decision

We will make one session ID for each launch of the app: a UUID string, made when `TurnCoordinator` is created.
The app creates one coordinator at launch, and every turn of that coordinator sends the same ID.
The ID is not stored, so the next launch starts a new conversation.

The initializer takes the ID as a parameter with the UUID as its default, so tests can pass a fixed ID.

## Consequences

- Follow-up questions keep their context, also across several presses of the talk button.
- Closing the app starts a new conversation. A conversation that the user wants to keep across launches is not possible.
- Old sessions stay in the gateway until `SESSION_TTL` removes them. The app does not delete them when it closes.
- The spoken "new conversation" command in Milestone 7 will need a way to change the ID, or a new coordinator.
- We did not choose these alternatives:
  - A new ID for every turn. Follow-up questions would lose their context.
  - An ID stored in `UserDefaults`. The conversation would grow over days, and the app would need a way to reset it
    before Milestone 7.
