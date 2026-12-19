# 0038. The media button is a trigger only while armed mode is on

- Date: 2026-12-19
- Status: Superseded by [0041](0041-only-a-sure-press-of-a-media-button-counts.md)

## Context

Trigger T3 of `docs/PLAN.md` is a tap on the glasses that arrives as a media button, through `MPRemoteCommandCenter` (the iOS API
for headset and lock-screen media buttons). The plan marks it as **VERIFY**, for two reasons:

- iOS sends media buttons only to the "Now Playing" app.
- In call mode (HFP), a headset may send call buttons and not media buttons. Developers report on Apple's forums that their app gets no
  media button then. The app uses call mode, because the glasses microphone needs it.

The SDK has one more rule: a session that does not mix with others may go active in the background only when the app is the
"Now Playing" app. Armed mode needs this after a phone call
([ADR 0036](0036-interruptions-and-lost-routes-in-milestone-4.md)).

## Decision

We will add `RemoteCommandTrigger` to `CMGTriggers`, as the smallest test that can answer the question.

1. Play, pause and the play/pause button each count as one press. A press does the same as the talk button.
2. The trigger works only while the switch for armed mode is on. It also shows the app as "Now Playing".
3. It follows the switch and not the state of armed mode. During a phone call the app stays "Now Playing", so that armed mode can
   take the audio back.
4. The Home screen shows the last trigger and where it came from. So the hardware check can tell a tap that did not arrive from a tap
   that did nothing.

## Consequences

- **VERIFY** on the glasses: does a tap arrive at all? If not, the App Intent ([ADR 0037](0037-app-intent-background-or-foreground.md))
  is the trigger for a locked phone, as risk R1 in the plan expects. The trigger can then go away, but "Now Playing" must stay for
  armed mode.
- With armed mode on, the lock screen and the Control Center show "Claude Meta Glass" as playing. Their play button is a trigger too.
- With armed mode on, a tap on the glasses does not start music. Music that the user starts in another app pauses armed mode,
  and that app becomes "Now Playing" and gets the taps.
- We did not choose these alternatives:
  - The trigger also on demand. Between turns the app has no audio, so iOS would send the button to the music app. During a
    turn, the app would take the button from music for a trigger that a button on the screen does better.
  - The volume buttons, or the next and previous buttons. The glasses use them for something else.
  - The touchpad events of Meta's toolkit (trigger T4). It comes after Milestone 5, with the toolkit.
