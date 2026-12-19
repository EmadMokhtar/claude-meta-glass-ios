# 0035. Armed mode keeps the audio engine running between turns

- Date: 2026-12-19
- Status: Accepted

## Context

Milestone 4 wants a question with the phone locked in a pocket. iOS has two rules against it:

- An app may start to record only while it is on the screen. Apple's engineers say so on the developer forums, and
  risk R2 in `docs/PLAN.md` expects it.
- iOS suspends an app in the background soon after its audio stops. The `audio` value of `UIBackgroundModes` keeps an app awake only
  while it plays or records. An active audio session alone does not count.

The plan names two lifetimes for the session: on demand (the default) and armed. It says that armed mode needs the `audio`
background mode, and that a locked phone probably needs armed mode.

[ADR 0031](0031-keep-the-screen-awake-during-a-turn.md) asks Milestone 4 to decide how a turn survives a locked phone.

## Decision

We will add armed mode to `VoiceSession` ([ADR 0034](0034-voice-session-owns-the-session-lifetime.md)).

1. Armed mode is a switch in Settings, and it is off until the user turns it on. It starts while the app is on the screen.
2. While it is on, the session stays active and the engine keeps running between turns, with the microphone input open and no
   tap on it. So the sound is not read between turns. A turn installs the tap of the recogniser, as before.
3. A turn in armed mode does not activate or deactivate the session. A turn on demand still does both.
4. When iOS stops the engine, for example because the glasses were folded, armed mode starts it again. A turn that runs looks after
   the engine itself, and armed mode follows at its end.
5. A change that iOS refuses is tried 10 times, every 0.5 seconds. Then armed mode stops, releases the session and says so
   on the Home screen. It tries again when the app comes to the foreground.
6. The app gets `UIBackgroundModes` with `audio`. So a turn on demand also goes on when the phone locks in the middle of it.

## Consequences

- A trigger can start a turn while the phone is locked, because nothing new starts to record: the engine runs already.
- It has a cost, which the Settings screen names. iOS shows the orange microphone dot the whole time, and the battery of the phone
  and of the glasses drains faster. So it is not the default.
- Music and armed mode exclude each other. Our session does not mix with other audio, so music pauses when armed mode starts.
  Music that the user starts later interrupts the session, and armed mode pauses until it ends. The plan expects music at call
  quality instead. That needs a session that mixes (`mixWithOthers`), and iOS does not let such a session start to record from the background
  after a call. **VERIFY** what happens with music on the phone.
- **VERIFY:** the app stays awake for a long time. A developer reports that iOS 26.5 ended an app after about 50 seconds of
  recording in the background. If this happens here, the first thing to try is a tap that drops its buffers, so that iOS
  sees a real recording. Only `keepRunning()` in `AudioEngineController` changes then.
- After a restart of the phone, or after iOS ended the app, the user must open the app once.
- The changes of the session run one after the other. A trigger that arrives while armed mode starts waits for it, and
  there is one activation.
- We did not choose these alternatives:
  - `AudioRecordingIntent` with a Live Activity (iOS 18 and later). It needs a widget extension, and developers report that the
    activation still fails on the Lock Screen. Look at it again if armed mode does not hold.
  - Play silence in a loop and open the microphone only for a turn. iOS refuses a new recording from the background.
  - Armed mode as the default. Every user would pay the cost, also those who only use the button.
  - A session that mixes with music. See above.
  - Keep trying for ever. Each attempt could take the audio from another app, and the user would not learn that it fails.
