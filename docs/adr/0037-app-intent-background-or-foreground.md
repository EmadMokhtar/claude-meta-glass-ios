# 0037. The App Intent works in the background when it can, and opens the app when it must

- Date: 2026-12-19
- Status: Accepted

## Context

Trigger T2 of `docs/PLAN.md` is an App Intent (an action that iOS can start from the Action Button, a Shortcut, Back Tap or Siri).
The plan marks its behaviour on a locked phone as **VERIFY**.

iOS lets an app start to record only while it is on the screen. With armed mode
([ADR 0035](0035-armed-mode-keeps-the-engine-running.md)) the app records already, so a turn can start in the background. Without it,
the app must come to the screen first.

An intent with `openAppWhenRun = true` always opens the app, so a locked phone always asks for the passcode. The value is fixed for
each intent. iOS 26 replaces it with `supportedModes`, where an intent can start in the background and come to the screen while it
runs. Before iOS 26, `ForegroundContinuableIntent` does the same, and asks the user first.

## Decision

We will have one intent, `StartListeningIntent`, in the app target.

1. It may run while the phone is locked (`alwaysAllowed`).
2. When `TurnCoordinator.canStartInBackground` is true, it stays in the background. That is the case when armed mode has the audio,
   when armed mode is paused and may get the audio back, and when a turn runs already.
3. Otherwise it brings the app to the screen, and then triggers. On iOS 26 and later it does not ask first.
4. It calls `trigger(from: .appIntent)` once, so it does the same as the talk button in every state. It returns at once.
   A long run would keep Siri on the screen, and Siri would keep the audio.
5. When the audio check uses the audio, it fails with a sentence that says what to do.
6. An `AppShortcutsProvider` gives it two Siri phrases, "Talk to Claude Meta Glass" and "Ask Claude Meta Glass".

## Consequences

- One action to choose for the Action Button. It works with armed mode on and off.
- With armed mode off and a locked phone, iOS asks for the passcode. This is a rule of iOS, not of the app.
- The app registers the coordinator in the `init` of the app, because iOS can start the app with no screen.
- The app target has no unit tests. The decision "background or not" is in `CMGCore` and has tests. The call of the iOS functions
  is checked on the phone.
- We did not choose these alternatives:
  - `openAppWhenRun = true`. It asks for the passcode also in armed mode, so it can never work from a pocket.
  - Two intents, one for each way. The user would have to choose the right one, and choose again after a change in Settings.
  - `AudioRecordingIntent` with a Live Activity. See ADR 0035.
  - `iOS 26` as the minimum version. It would remove the old path, but the plan needs only iOS 17.2.
