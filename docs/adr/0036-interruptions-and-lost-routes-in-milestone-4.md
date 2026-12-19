# 0036. Interruptions and lost routes: the turn stops, and armed mode comes back

- Date: 2026-12-19
- Status: Superseded by [0040](0040-interruptions-resets-and-other-audio.md)
- Supersedes [0027](0027-interruptions-and-lost-routes-in-milestone-3.md)

## Context

[ADR 0027](0027-interruptions-and-lost-routes-in-milestone-3.md) stops a running turn when an interruption begins or the route
is lost, and changes nothing in every other case. It left three points to Milestone 4:

- What happens when an interruption ends. With armed mode
  ([ADR 0035](0035-armed-mode-keeps-the-engine-running.md)) this matters: after a phone call the phone is in the pocket again,
  and nobody opens the app.
- The Home screen starts the observer in `.task`. A trigger such as an App Intent can start the app without that screen.
- A trigger that skips the button needs a guard. [ADR 0033](0033-audio-ownership-guard.md) has it now.

Apple says that an interruption that begins may have no end event. `shouldResume` is a hint for an app that plays. Siri also
interrupts the session, and it starts the App Intent before it gives the audio back.

## Decision

These rules of ADR 0027 stay:

1. Only two events stop a running turn: an interruption that begins, and a route change with the reason `oldDeviceUnavailable`.
2. The stop cancels the turn task. The voice stops first. Nothing is spoken after the stop, and the stop sets no failure of its own.
3. After an interruption nobody calls `deactivate()`, because iOS has done it.
4. The state stays busy until the cleanup has ended. In idle, an event changes nothing for the turn.

These rules are new:

5. The app starts the observer when it creates its parts, not the Home screen. The coordinator reads the events, stops its turn,
   and then gives every event to `VoiceSession`.
6. When an interruption begins, armed mode pauses and stops the engine. When it ends, armed mode takes the session again
   and starts the engine, with the attempts of ADR 0035. It does this with and without `shouldResume`.
7. A stopped turn never resumes. The user starts a new one.
8. A trigger during a pause starts a turn that waits for the audio, with the same attempts, about 5 seconds. So a
   question that Siri started is not lost. During a phone call iOS refuses, and the turn ends with a failure.
9. When no end event comes, armed mode stays paused until the app is opened.

## Consequences

- After a call, a trigger works again without opening the app, when iOS gives the session back. **VERIFY** on the phone: the SDK
  says that a session that does not mix with others may go active in the background only when the app is the "Now Playing" app.
- The app takes the audio back after every interruption, also when another app played music in the meantime. This is what the user asked
  for with the switch. On demand, the app takes nothing back.
- The old notifications stay (`interruptionNotification`), because the app supports iOS 17.2. iOS 27 has new ones. Check this when the
  minimum version goes up.
- We did not choose these alternatives:
  - Follow `shouldResume`. iOS often leaves it out for an app that records, and then armed mode would end with the first call.
  - Resume the turn after a call. The question is old by then, and the user may still talk to somebody.
  - A notification that asks the user to open the app. It can come later, if the hardware check shows that iOS refuses often.
