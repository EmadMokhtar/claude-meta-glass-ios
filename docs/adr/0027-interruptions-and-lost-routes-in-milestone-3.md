# 0027. Interruptions and lost routes stop the turn in Milestone 3

- Date: 2026-12-04
- Status: Superseded by [0036](0036-interruptions-and-lost-routes-in-milestone-4.md)

## Context

The last row of the "Turn state machine" table in `docs/PLAN.md` says: in any state, an audio interruption or a route
change goes to idle and cancels everything, because "a phone call always wins". The plan's Milestone 4 list also has
"Handling of interruptions and route changes", and its "Done when" says that a phone call during a turn does not break the app.

[ADR 0013](0013-audio-test-stops-on-route-loss-or-interruption.md) handled the two events for the audio check of Milestone 2
and left the full rules to Milestone 4.

A turn of Milestone 3 holds the audio session, the microphone input, the voice and a network request at the same time.
The user wears the glasses and may fold them, or get a phone call, at any moment. The first hardware test of the voice
loop includes both cases. So the table's last row cannot wait for Milestone 4.

## Decision

We will handle the last row of the state table in Milestone 3.

1. `TurnCoordinator.observeAudioSession()` reads the events of the audio session. The Home screen starts it once, in `.task`.
2. Only two events stop a running turn: an interruption that begins, and a route change with the reason
   `oldDeviceUnavailable` (the device in use went away, for example the glasses were folded).
   Every other route change, and the end of an interruption, change nothing. The user starts a new turn by hand.
3. The stop cancels the turn task. The voice stops first, also an error sentence. Then the transcriber, the answer stream
   and a cue that plays are cancelled.
4. An interruption does not call `deactivate()`, because iOS has already deactivated the session. A lost route does call it,
   because the session is still active.
5. Nothing is spoken after the stop, and the stop sets no failure of its own. The glasses may not play a sentence any more,
   and a phone call has the audio. This also holds for a sentence that was about to start: when the stop comes while iOS
   starts the session, the sentence of a denied permission is not spoken. That failure was found before the stop, so it
   stays on the screen.
6. The state stays busy until the cleanup has ended. The turn task does the cleanup, as for every other end of a turn: it stops
   the engine, releases the session, and then goes to idle. So a new turn cannot start while the old one still releases the session.
7. In idle, an event changes nothing. A turn that an event has stopped is not stopped a second time.

## Consequences

- Folding the glasses or a phone call ends the turn in every state: listening, thinking and speaking, also while an error
  sentence plays. The user presses Talk again.
- The times of an answer that was speaking when the turn stopped are kept, as after barge-in.
- An interruption that cuts an error sentence leaves that failure on the screen. The interruption itself sets none.
- Milestone 4 still decides what happens when an interruption ends. Today nothing resumes by itself.
- We did not choose these alternatives:
  - Leave the row for Milestone 4. A turn could then go on after a call or after the glasses were folded, with nobody
    to hear it.
  - Stop on every route change. A route change has many reasons. Some come from the app itself, for example a category
    change when the session is set up. Unfolding the glasses is no reason to stop.
  - Speak a sentence after the stop. See point 5.
  - Call `deactivate()` after an interruption too. iOS has done it already.

### Notes for Milestone 4

- **A late interruption.** iOS can deactivate the audio session of a suspended app and tell the app only when it runs again.
  A late "interruption began" notification that arrives while a new turn runs, for example a turn that a trigger started from
  the background, would stop that turn and skip `deactivate()`.
  Apple names this case `AVAudioSession.InterruptionReason.appWasSuspended`. The name was checked in the iOS 27.2 SDK header:
  it is deprecated, and the header says that notifications with this reason are not present from iOS 16 on. The app needs
  iOS 17.2, so the case may not happen. Milestone 4 must test a turn that starts from the background on the phone.
  It must not rely on that reason: `AudioSessionEvent.interruptionBegan` carries no reason today.
- **The new interruption API.** The iOS 27 SDK marks the keys of the interruption notification as deprecated and names
  `AVAudioSessionDidBecomeInactiveNotification` and `AVAudioSessionResumptionRecommendationNotification` instead. The app keeps
  the old notification, because its minimum is iOS 17.2. Check this when the minimum version goes up.
- **Triggers that skip the button.** The audio check and the talk button keep each other away only in the user interface
  ([ADR 0028](0028-input-bus-ownership.md)). A trigger of Milestone 4 that does not use the button, such as an App Intent or
  a remote command, needs a guard in the coordinator.
