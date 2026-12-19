# Milestone 4: Hands-Free Trigger and Background Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Start a question with the phone locked in your pocket, from an App Intent (Action Button, Shortcut, Siri) or a tap on the glasses, and survive a phone call.

**Architecture:** A new `VoiceSession` (CMGCore) owns the life of the audio session for voice. In on-demand mode it activates the session for one turn, as today. In armed mode it keeps the session active and the audio engine running between turns, so iOS keeps the app alive in the background. `TurnCoordinator` stops calling the audio session itself and asks `VoiceSession`. `AudioOwnership` (CMGCore) keeps the audio check and voice apart for every trigger, not only for the button. Two thin triggers call the same `TurnCoordinator.trigger(from:)`: `StartListeningIntent` (app target) and `RemoteCommandTrigger` (CMGTriggers).

**Tech Stack:** Swift 6, SwiftUI, App Intents, MediaPlayer (`MPRemoteCommandCenter`), AVFAudio, Swift Testing.

**Spec:** `docs/PLAN.md` ("Audio session" with its two lifetime modes, "Triggers" T2 and T3, "Info.plist and capabilities", "Milestone 4", risks R1, R2 and R10). Open points left for this milestone: the notes at the end of ADR 0027, ADR 0028 "Consequences", ADR 0031 "Consequences".

## Facts checked on 2026-12-19

| Fact | Source |
| --- | --- |
| Recording must begin while the app is in the foreground. | Apple engineer on the developer forums (search result; the thread page could not be opened) |
| A non-mixable session may go active in the background only when the app is the Now Playing app (`CannotInterruptOthers`). | `AudioSessionTypes.h`, iOS 27.3 SDK |
| `AudioRecordingIntent` (iOS 18) must start a Live Activity, or the recording stops. Developers report that `setActive` still fails on the Lock Screen. | Apple documentation; forum title (search result) |
| `openAppWhenRun` is fixed per intent. From iOS 26, `supportedModes` with `.background` and `.foreground(.dynamic)` lets one intent choose while it runs. Before iOS 26, `ForegroundContinuableIntent` does the same. | `AppIntents.swiftinterface`; a draft with both type-checks for iOS 17.2 in Swift 6 |
| An intent with `alwaysAllowed` also runs while the phone is locked. | Apple documentation |
| One developer reports that iOS 26.5 ends an app after about 50 s of recording in the background. | Forum (search result), no answer. **VERIFY** |
| Several developers report that headset buttons do not reach `MPRemoteCommandCenter` in call mode (HFP). | Forum (search results). **VERIFY** |
| The gateway token is readable on a locked phone. | `KeychainTokenStore` uses `kSecAttrAccessibleAfterFirstUnlock` |

## Global Constraints

- Swift 6 language mode, strict concurrency. iOS 17.2 deployment target. UI code on `@MainActor`.
- No force unwrap (`!`) outside tests.
- Only `CMGAudio` and `CMGSpeech` import `AVFoundation`, `AVFAudio` or `Speech`. Only `CMGTriggers` imports `MediaPlayer`. Only the app target imports `AppIntents`. `CMGCore` imports none of them.
- Every external part sits behind a protocol in `CMGCore`; tests use fakes.
- On demand is the default lifetime. Armed mode is a setting, and it is off until the user turns it on.
- "A phone call always wins": an interruption or a lost route stops the running turn. A stopped turn never resumes by itself.
- New tests use Swift Testing (`import Testing`, `@Test`, `#expect`). Suites that wait have `.timeLimit(.minutes(1))`.
- Every decision gets an ADR in `docs/adr/`, with its row in `docs/adr/README.md`, in the same commit. An accepted ADR is superseded, never edited.
- Conventional Commits. Run `make build` and `make test` before a task counts as done.

## Review Focus

1. A phone call comes while the app is armed and idle: after the call, a trigger works without opening the app. Test in Task 3.
2. iOS refuses to give the session back after the call: the Home screen says that armed mode stopped, and opening the app starts it again. Test in Task 3.
3. A trigger arrives while armed mode is still starting, or while Siri still holds the audio: one activation, one turn, no lost question. Test in Task 3.
4. A trigger arrives while the audio check runs or holds the session: no crash and no turn, and the caller is told why. Tests in Tasks 1 and 5.
5. The glasses are folded and unfolded while armed and idle: the engine starts again, also when the input has no format for a moment. Test in Task 3.

---

## File Structure

```text
Packages/CMGKit/Sources/
├── CMGCore/
│   ├── AudioOwnership.swift       (new) who uses the audio: the audio check or voice
│   ├── TriggerInterfaces.swift    (new) TriggerKind, TriggerResult, TriggerRecord, TriggerSource
│   ├── VoiceSession.swift         (new) the session's lifetime: on demand or armed
│   ├── AudioInterfaces.swift      + EngineKeeping, - CuePlaying.stop()
│   ├── AudioCheck.swift           claims AudioOwnership
│   ├── AppSettings.swift          + isArmedModeOn
│   └── TurnCoordinator.swift      uses VoiceSession, trigger(from:)
├── CMGAudio/AudioEngineController.swift   EngineKeeping, format check in record(for:)
└── CMGTriggers/RemoteCommandTrigger.swift (new) replaces the placeholder CMGTriggers.swift
ClaudeMetaGlass/
├── ClaudeMetaGlassApp.swift       composition: starts the observers, registers the intent dependency
├── Info.plist                     + UIBackgroundModes: audio
├── Intents/StartListeningIntent.swift, Intents/ClaudeMetaGlassShortcuts.swift   (new)
└── Views/                         HomeView, TalkSection, AudioCheckSection, SettingsView
Tests: CMGCoreTests (+AudioOwnershipTests, VoiceSessionTests, ArmedModeTests, TurnCoordinatorTriggerTests), CMGTriggersTests (new target)
```

---

### Task 1: One owner of the audio, and a trigger that can be refused

**Files:** Create `CMGCore/AudioOwnership.swift`, `CMGCore/TriggerInterfaces.swift`, `Tests/CMGCoreTests/AudioOwnershipTests.swift`, `Tests/CMGCoreTests/TurnCoordinatorTriggerTests.swift`. Modify `CMGCore/AudioCheck.swift`, `CMGCore/TurnCoordinator.swift`, `ClaudeMetaGlass/ClaudeMetaGlassApp.swift`, `ClaudeMetaGlass/Views/TalkSection.swift`, `Tests/CMGCoreTests/AudioCheckTests.swift`. ADR `0033-audio-ownership-guard.md`.

**Interfaces (Produces):**
```swift
@MainActor @Observable public final class AudioOwnership {
    public enum Owner: Sendable, Equatable { case audioCheck, voice }
    public private(set) var owner: Owner?
    public init()
    @discardableResult public func claim(_ newOwner: Owner) -> Bool   // true when free, or held by newOwner already
    public func release(_ oldOwner: Owner)                             // does nothing when another owner holds it
}
public enum TriggerKind: String, Sendable { case button, appIntent, mediaButton }
public enum TriggerResult: Sendable, Equatable { case accepted, ignoredWhileThinking, audioInUse }
public struct TriggerRecord: Sendable, Equatable { public let kind: TriggerKind; public let result: TriggerResult }
@MainActor public protocol TriggerSource: AnyObject { var events: AsyncStream<TriggerKind> { get }; func start(); func stop() }

// TurnCoordinator
@discardableResult public func trigger(from kind: TriggerKind = .button) -> TriggerResult
public private(set) var lastTrigger: TriggerRecord?
// TurnCoordinator.init and AudioCheck.init get a new parameter: ownership: AudioOwnership
```

Rules: `AudioCheck` claims `.audioCheck` before a test or a hold, and releases it when no test runs and the session is not held, also after an interruption. A refused claim makes its action do nothing. `TurnCoordinator` claims `.voice` in `trigger(from:)` when idle, before the state changes, and releases it when the turn's cleanup has ended. `TalkSection` keeps its hints, and reads them from `AudioCheck` as today.

- [ ] **Step 1: Write the failing tests**

```swift
// AudioOwnershipTests
@Test func theSecondOwnerIsRefusedUntilTheFirstReleases() {
    let ownership = AudioOwnership()
    #expect(ownership.claim(.audioCheck))
    #expect(ownership.claim(.audioCheck))      // the same owner may claim again
    #expect(!ownership.claim(.voice))
    ownership.release(.voice)                  // not the owner: nothing changes
    #expect(ownership.owner == .audioCheck)
    ownership.release(.audioCheck)
    #expect(ownership.claim(.voice))
}
// TurnCoordinatorTriggerTests (same set-up as TurnCoordinatorInterruptionTests, plus `ownership`)
@Test func aTriggerWhileTheAudioCheckOwnsTheAudioIsRefused() {
    ownership.claim(.audioCheck)
    #expect(coordinator.trigger(from: .appIntent) == .audioInUse)
    #expect(coordinator.state == .idle)
    #expect(coordinator.lastTrigger == TriggerRecord(kind: .appIntent, result: .audioInUse))
    #expect(log.entries.isEmpty)
}
@Test func aTriggerWhileThinkingIsReportedAsIgnored() async {
    await ask()
    #expect(coordinator.trigger(from: .mediaButton) == .ignoredWhileThinking)
    #expect(coordinator.state == .thinking)
}
@Test func theTurnReleasesTheAudioAfterItsCleanup() async {
    await startListening()
    #expect(ownership.owner == .voice)
    coordinator.trigger()
    await waitUntil { coordinator.state == .idle }
    #expect(ownership.owner == nil)
}
// AudioCheckTests
@Test func theTestDoesNothingWhileVoiceOwnsTheAudio() async {
    ownership.claim(.voice)
    await check.runLoopbackTest()
    await check.setSessionActive(true)
    #expect(check.phase == .idle)
    #expect(!check.isSessionActive)
    #expect(log.entries.isEmpty)
}
@Test func aHeldSessionKeepsTheAudioUntilAnInterruptionOrTheSwitch() async   // owner == .audioCheck after setSessionActive(true);
                                                                             // nil after setSessionActive(false); nil after .interruptionBegan
```
- [ ] **Step 2:** `make test-kit`. Expected: it does not compile (`AudioOwnership` is unknown).
- [ ] **Step 3:** Implement the interfaces and rules above. The composition creates one `AudioOwnership` and passes it to both.
- [ ] **Step 4:** `make build && make test`. Expected: TEST SUCCEEDED, with every older test still passing.
- [ ] **Step 5:** Commit `feat(core): refuse a trigger while the audio check uses the audio` with ADR 0033 (it adds the coordinator guard that ADR 0028 asks for).

### Task 2: VoiceSession, on demand

This task changes no behaviour. It moves the start and the end of the session out of `TurnCoordinator`.

**Files:** Create `CMGCore/VoiceSession.swift`, `Tests/CMGCoreTests/VoiceSessionTests.swift`. Modify `CMGCore/AudioInterfaces.swift`, `CMGCore/TurnCoordinator.swift`, `CMGAudio/AudioEngineController.swift` (conformance only), `ClaudeMetaGlassApp.swift`, `Tests/CMGCoreTests/Fakes/AudioFakes.swift`, and the three `TurnCoordinator…Tests` set-ups.

**Interfaces (Produces):**
```swift
// AudioInterfaces.swift. CuePlaying loses stop(): only the coordinator used it.
@MainActor public protocol EngineKeeping: AnyObject {
    /// Called when iOS stopped the engine, for example because the route changed.
    var onEngineStopped: (@MainActor () -> Void)? { get set }
    /// Starts the engine when it does not run. Does nothing when it runs.
    func keepRunning() throws
    /// Stops all audio input and output of the engine.
    func stop()
}
@MainActor @Observable public final class VoiceSession {
    public init(session: any AudioSessionManaging, engine: any EngineKeeping, microphone: any MicrophonePermission,
                ownership: AudioOwnership, clock: any TurnClock)
    var events: AsyncStream<AudioSessionEvent> { get }   // the events of `session`
    func claimForTurn() -> Bool                          // claims .voice
    func beginTurn() async throws                        // on demand: activate(mode: .standard). When it throws, it has released .voice
    func endTurn(interrupted: Bool) async                // on demand: engine.stop(), then deactivate() unless interrupted, then release .voice
}
// TurnCoordinator.init: `voice: VoiceSession` replaces `session:` and `ownership:`
```
`FakeEngine: EngineKeeping` logs `"engine.keepRunning"` and `"engine.stop"`, has `keepRunningErrors: [FakeAudioError]` (one is thrown and removed per call), and `simulateStop()` calls `onEngineStopped`. In the coordinator tests `"cue.stop"` becomes `"engine.stop"`; no other expectation changes.

- [ ] **Step 1: Write the failing tests** in `VoiceSessionTests`

```swift
@Test func onDemandActivatesForTheTurnAndReleasesAfterIt() async throws {
    #expect(voice.claimForTurn())
    try await voice.beginTurn()
    await voice.endTurn(interrupted: false)
    #expect(log.entries == ["activate(default)", "engine.stop", "deactivate"])
    #expect(ownership.owner == nil)
}
@Test func afterAnInterruptionTheSessionIsNotDeactivated() async throws {
    #expect(voice.claimForTurn())
    try await voice.beginTurn()
    await voice.endTurn(interrupted: true)
    #expect(log.entries == ["activate(default)", "engine.stop"])
}
@Test func aRefusedActivationThrowsAndReleasesTheAudio() async   // activationError set: beginTurn throws it, owner == nil, log == ["activate(default)"]
```
- [ ] **Step 2:** `make test-kit`. Expected: it does not compile.
- [ ] **Step 3:** Implement. `TurnCoordinator.runTurnSteps()` calls `voice.beginTurn()` and `voice.endTurn(interrupted: sessionStop == .interrupted)`. After a failed `beginTurn()` it does not call `endTurn`: the turn ends with the failure `.audio(...)`, or the denied permission, and with no further audio call, as today.
- [ ] **Step 4:** `make build && make test`. Expected: TEST SUCCEEDED.
- [ ] **Step 5:** Commit `refactor(core): move the session lifetime into VoiceSession`.

### Task 3: Armed mode in VoiceSession

**Files:** Modify `CMGCore/VoiceSession.swift`, `CMGCore/TurnCoordinator.swift`. Create `Tests/CMGCoreTests/ArmedModeTests.swift`. ADRs `0034-armed-mode-keeps-the-engine-running.md` and `0035-interruptions-and-lost-routes-in-milestone-4.md` (supersedes 0027).

**Interfaces (Produces):**
```swift
public enum ArmedState: Sendable, Equatable {
    case off
    case starting
    case armed
    /// A call, Siri or another app has the audio. Armed mode comes back when it ends.
    case paused
    /// Armed mode is on, but it does not hold the audio. Opening the app tries again.
    case stopped(ArmedStop)
}
public enum ArmedStop: Sendable, Equatable { case microphoneDenied, audioInUse, refused(String) }
// VoiceSession
public private(set) var armedState: ArmedState
public private(set) var armedSince: Date?                 // nil unless .armed
public var onArmedSwitch: (@MainActor (Bool) -> Void)?    // follows the switch, not the state
public func setArmed(_ on: Bool) async
public func rearmIfNeeded() async                         // call it when the app comes to the foreground
func handle(_ event: AudioSessionEvent)                   // TurnCoordinator.handle(_:) calls it after its own work
// TurnCoordinator
public var canStartInBackground: Bool { get }             // a turn runs, or armedState is .armed or .paused
```

Rules, when the switch is on:

| Event | No turn runs | A turn runs |
| --- | --- | --- |
| `setArmed(true)` | ask for the microphone, claim `.voice`, activate, `keepRunning()` → armed | the session is active already → armed when the turn ends |
| `setArmed(false)` | `engine.stop()`, `deactivate()`, release → off | off; the turn goes on and releases the session at its end |
| the turn begins | – | armed: no call to the session. Paused or stopped: activate with retries |
| the turn ends | – | keep the session, `keepRunning()`, keep `.voice` |
| interruption begins | `engine.stop()` → paused | the turn stops, then the same |
| interruption ends, with or without `shouldResume` | activate with retries, `keepRunning()` → armed | the same, after the cleanup of the turn |
| route change, or `onEngineStopped` | `keepRunning()` with retries | nothing; the end of the turn calls `keepRunning()` |

- Retries: every 0.5 s on the injected clock, 10 attempts in all. After the last one the state is `.stopped(.refused(text))`; for `beginTurn()` the error is thrown as well.
- Session changes run one at a time, in the order they were asked for. `setArmed(false)` cancels the retries.
- `rearmIfNeeded()` acts only in `.paused` and `.stopped`.
- Voice gives up `.voice` when no turn runs and the state is `.off` or `.stopped`. `rearmIfNeeded()` and the next turn claim it again.
- A denied microphone gives `.stopped(.microphoneDenied)`; an audio check in use gives `.stopped(.audioInUse)`.

- [ ] **Step 1: Write the failing tests.** The set-up is the one of `TurnCoordinatorInterruptionTests`, with `observe()` running, because the events reach `VoiceSession` through the coordinator. `arm()` is a helper: `await voice.setArmed(true)`, then `log` is read from that point on (`newEntries`).

```swift
@Test func armingKeepsTheSessionAndTheEngine() async {
    await voice.setArmed(true)
    #expect(log.entries == ["permission", "activate(default)", "engine.keepRunning"])
    #expect(voice.armedState == .armed)
    #expect(ownership.owner == .voice)
}
@Test func anArmedTurnNeitherActivatesNorDeactivates() async {
    await arm()
    await startListening()
    clock.advance(by: .seconds(6))
    await waitUntil { coordinator.state == .idle }
    #expect(newEntries == ["permission", "speech-permission", "cue(start)", "transcribe(en-US)", "transcriber.cancel", "cue(end)", "engine.keepRunning"])
    #expect(voice.armedState == .armed)
}
@Test func aCallWhileIdlePausesAndComesBackByItself() async {
    await arm()
    session.send(.interruptionBegan)
    await waitUntil { voice.armedState == .paused }
    session.send(.interruptionEnded(shouldResume: false))
    await waitUntil { voice.armedState == .armed }
    #expect(newEntries == ["engine.stop", "activate(default)", "engine.keepRunning"])
}
@Test func aCallDuringATurnStopsItAndTheTurnDoesNotResume() async         // ends armed and idle; transcribe(...) appears once
@Test func aRefusedReturnStopsAfterTenAttemptsAndOpeningTheAppRetries() async {
    await arm()
    session.activationError = FakeAudioError(message: "no")
    session.send(.interruptionBegan); session.send(.interruptionEnded(shouldResume: true))
    await advanceThroughRetries()                                         // helper: 9 times 0.5 s, each after the sleeper waits
    #expect(voice.armedState == .stopped(.refused(String(describing: FakeAudioError(message: "no")))))
    #expect(newEntries.filter { $0 == "activate(default)" }.count == 10)
    session.activationError = nil
    await voice.rearmIfNeeded()
    #expect(voice.armedState == .armed)
}
@Test func aTriggerWhileArmingStartsOneTurnAfterOneActivation() async     // activationGate closed, trigger, open: one "activate(default)", state .listening
@Test func aTriggerWhileSiriHoldsTheAudioWaitsForIt() async               // paused, activationError for 2 attempts, then nil: state .listening, failure nil
@Test func foldingTheGlassesWhileIdleStartsTheEngineAgain() async {
    await arm()
    engine.keepRunningErrors = [FakeAudioError(message: "no input"), FakeAudioError(message: "no input")]
    session.send(Self.routeLost)
    await advance(retries: 2)
    #expect(newEntries == ["engine.keepRunning", "engine.keepRunning", "engine.keepRunning"])
    #expect(voice.armedState == .armed)
}
@Test func anEngineThatIOSStoppedStartsAgain() async                      // engine.simulateStop(): one more "engine.keepRunning"
@Test func turningArmedOffDuringATurnReleasesTheSessionAtItsEnd() async   // ends with ["engine.stop", "deactivate"], state .off, owner nil
@Test func aDeniedMicrophoneStopsArmedMode() async                        // .stopped(.microphoneDenied), no "activate"
@Test func canStartInBackgroundFollowsTheTurnAndTheArmedState() async     // off+idle false, off+listening true, armed true, paused true, stopped false
```
- [ ] **Step 2:** `make test-kit`. Expected: it does not compile.
- [ ] **Step 3:** Implement the rules table. `armedSince` uses an injected `now: @MainActor () -> Date`, default `{ Date() }`.
- [ ] **Step 4:** `make build && make test`. Expected: TEST SUCCEEDED.
- [ ] **Step 5:** Commit `feat(core): add armed mode to the voice session` with both ADRs. ADR 0034 says why the engine must run (an active session alone does not keep the app awake), what it costs (the orange microphone dot, call-quality music, battery) and the fallback if iOS still ends the app: a tap that drops its buffers. ADR 0035 keeps points 2 to 7 of ADR 0027, moves the observer from the Home screen to the composition, and adds the return of armed mode after an interruption. It says that the turn never resumes.

### Task 4: Armed mode in the app

**Files:** Modify `CMGAudio/AudioEngineController.swift`, `CMGCore/AppSettings.swift`, `ClaudeMetaGlass/Info.plist`, `ClaudeMetaGlassApp.swift`, `Views/HomeView.swift`, `Views/SettingsView.swift`, `Views/AudioCheckSection.swift`, `Tests/CMGCoreTests/SettingsStoreTests.swift`, `Tests/CMGAudioTests/InputFormatTests.swift`.

**Interfaces:** Consumes `VoiceSession` (Task 3). Produces `SettingsStore.isArmedModeOn: Bool` (key `cmg.armedMode`, default `false`).

- [ ] **Step 1: Failing tests:** `#expect(!SettingsStore(defaults: defaults).isArmedModeOn)`; after setting `true`, a second store on the same defaults reads `true`.
- [ ] **Step 2:** `make test-kit`. Expected: it does not compile. Then add the setting and see it pass.
- [ ] **Step 3: Engine.** `keepRunning()` is `_ = try runningGraph()`. The configuration observer also calls `onEngineStopped` on the main actor. `record(for:)` calls `Self.checkInputFormat(...)` before it installs the tap (parked ruling R40).
- [ ] **Step 4: Info.plist.** Add `UIBackgroundModes` with the one value `audio`.
- [ ] **Step 5: Composition.** `AppComposition.init` starts one long-lived task for `coordinator.observeAudioSession()` and one for `audioCheck.observeSession()`. Remove both `.task` calls from `HomeView`: a trigger can start the app with no Home screen.
- [ ] **Step 6: Home and Settings.**
  - Settings: a section "Armed mode" with a toggle. Footer: "Keeps the microphone ready while the phone is locked, so a trigger can start a question. iOS shows the orange microphone dot, music plays at call quality, and the battery drains faster."
  - Home: one line under the gateway line. off → "Armed mode: off"; starting → "Armed mode: starting…"; armed → "Armed since 10:32"; paused → "Armed mode: paused by a call or another app"; stopped → "Armed mode stopped. Open the app again to restart it.", with "The microphone is not allowed." or "Turn off the audio check." for those two reasons.
  - When `scenePhase` becomes `.active`: `setArmed(true)` when the setting is on and the state is off, otherwise `rearmIfNeeded()`.
  - The audio check is also disabled while the state is not `.off`.
- [ ] **Step 7:** `make build && make test`. Expected: TEST SUCCEEDED. Then check the built app: `plutil -extract UIBackgroundModes json -o - <app>/Info.plist` prints `["audio"]`.
- [ ] **Step 8:** Commit `fix(audio): check the input format before a recording` (Step 3, R40 only), then `feat(app): add armed mode with background audio`.

**Hardware probe (the human, as soon as Task 4 is done; Tasks 5 and 6 do not wait for it):** turn armed mode on, put the glasses on, lock the phone, wait 10 minutes, unlock. Expected: "Armed since" still shows the first time. A new time, or "stopped", means that iOS ended or suspended the app. Then use the fallback of ADR 0034 before Task 7.

### Task 5: StartListeningIntent (trigger T2)

**Files:** Create `ClaudeMetaGlass/Intents/StartListeningIntent.swift`, `ClaudeMetaGlass/Intents/ClaudeMetaGlassShortcuts.swift`. Modify `ClaudeMetaGlassApp.swift`. ADR `0036-app-intent-background-or-foreground.md`.

**Interfaces:** Consumes `TurnCoordinator.canStartInBackground` (Task 3) and `trigger(from: .appIntent)` (Task 1).

```swift
struct StartListeningIntent: AppIntent, ForegroundContinuableIntent {
    static let title: LocalizedStringResource = "Talk to Claude"
    static let authenticationPolicy = IntentAuthenticationPolicy.alwaysAllowed
    @available(iOS 26.0, *) static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }
    @Dependency private var coordinator: TurnCoordinator
    @MainActor func perform() async throws -> some IntentResult
}
```

`perform()`: when `canStartInBackground` is false, continue in the foreground first (iOS 26: `continueInForeground(alwaysConfirm: false)` when `systemContext.currentMode == .background`; before: `requestToContinueInForeground()`). Then call the trigger once and return at once, so Siri lets go of the audio. `.audioInUse` throws an error with the text "Turn off the audio check in the app first." `.ignoredWhileThinking` is not an error.

`ClaudeMetaGlassShortcuts: AppShortcutsProvider` has one shortcut: phrases "Ask \(.applicationName)" and "Talk to \(.applicationName)", short title "Talk", image `eyeglasses`. `ClaudeMetaGlassApp.init()` creates the composition and registers the coordinator with `AppDependencyManager.shared.add(dependency:)`, before any scene exists.

- [ ] **Step 1:** Implement the two files and the registration. The decision itself is tested in Task 3 (`canStartInBackground…`) and Task 1 (refused trigger); the app target has no test target.
- [ ] **Step 2:** `make build && make test`. Expected: TEST SUCCEEDED, and no warning from `appintentsmetadataprocessor`.
- [ ] **Step 3:** In the built app, `Metadata.appintents/extract.actionsdata` names `StartListeningIntent` and has both phrases. If `supportedModes` is missing there, the getter was not read at build time: make it a literal that the tool accepts, and check again.
- [ ] **Step 4:** In the simulator, the Shortcuts app lists "Talk to Claude", and running it with armed mode off opens the app and starts listening.
- [ ] **Step 5:** Commit `feat(app): add the start listening intent` with ADR 0036. Alternatives not chosen: `AudioRecordingIntent` with a Live Activity (it needs a widget extension and iOS 18, and developers report that it fails on the Lock Screen; look at it again if armed mode fails), and `openAppWhenRun = true` (it would ask to unlock the phone also in armed mode).

### Task 6: RemoteCommandTrigger (trigger T3)

**Files:** Create `CMGTriggers/RemoteCommandTrigger.swift`, `Tests/CMGTriggersTests/RemoteCommandTriggerTests.swift`. Delete the placeholder `CMGTriggers/CMGTriggers.swift`. Modify `Package.swift` and `project.yml` (test target `CMGTriggersTests`), `ClaudeMetaGlassApp.swift`, `Views/TalkSection.swift`. ADR `0037-media-button-trigger-only-while-armed.md`.

**Interfaces (Produces):**
```swift
@MainActor public final class RemoteCommandTrigger: TriggerSource { public init() }   // events yields .mediaButton
/// Internal, so a fake can stand in for MPRemoteCommandCenter and MPNowPlayingInfoCenter.
@MainActor protocol MediaControls: AnyObject {
    func addHandlers(_ onPress: @escaping @Sendable () -> Void)   // toggle play/pause, play, pause
    func removeHandlers()
    func setNowPlaying(title: String?)                             // nil clears it
}
```

- [ ] **Step 1: Write the failing tests**

```swift
@Test func everyPressGivesOneEvent() async {
    trigger.start()
    controls.press(); controls.press()
    var events = trigger.events.makeAsyncIterator()
    #expect(await events.next() == .mediaButton)
    #expect(await events.next() == .mediaButton)
}
@Test func startingTwiceAddsTheHandlersOnce()        // controls.addCount == 1
@Test func stoppingRemovesTheHandlersAndTheTitle()   // removeCount == 1, title == nil, and a press gives no event
@Test func startingShowsTheAppAsNowPlaying()         // title == "Claude Meta Glass"
```
- [ ] **Step 2:** `make test-kit`. Expected: it does not compile.
- [ ] **Step 3:** Implement. The handler returns `.success`. Now Playing has the title and playback rate 1.0. The composition sets `voice.onArmedSwitch` to start and stop the trigger, and reads `events` in a long-lived task that calls `coordinator.trigger(from:)`. `TalkSection` shows "Last trigger: button / App Intent / tap on the glasses" with "ignored" or "refused" when it was not accepted, so the hardware check can see if a tap arrived.
- [ ] **Step 4:** `make build && make test`. Expected: TEST SUCCEEDED, with `CMGTriggersTests` in the list.
- [ ] **Step 5:** Commit `feat(triggers): add the media button trigger` with ADR 0037. It says why the trigger follows the armed switch: in on-demand mode it would take the play button away from music, and the app must stay Now Playing during a call, because iOS lets only that app take the audio back in the background.

### Task 7: Hardware check, results table and status

**Files:** Modify `README.md`, `CLAUDE.md`.

- [ ] **Step 1:** Add "Milestone 4 hardware check" to `README.md`, in the style of the Milestone 3 check: each step has an action and an expected result.
  - **A. Answer times:** steps 15 to 17 of the Milestone 3 check. They are still not measured.
  - **B. Triggers, armed mode off:** the App Intent with the phone unlocked; the same with the phone locked (expected: iOS asks to unlock, then the app listens). Show three ways to start it: the Action Button (iPhone 15 Pro and later), a Shortcut, and "Hey Siri, talk to Claude Meta Glass".
  - **C. Triggers, armed mode on:** the App Intent unlocked and locked; Siri locked; a tap on the glasses unlocked and locked, each with the "Last trigger" line; a tap while the voice speaks.
  - **D. Background:** lock the phone in the middle of an answer, with armed mode off; a turn after 30 minutes locked; fold and unfold the glasses while armed and locked, then a trigger.
  - **E. Calls:** a call during a turn while armed and locked; a call while armed and idle. After each, a trigger without opening the app.
  - **F. Cost:** the battery of the phone and of the glasses after one hour armed; the quality of music while armed.
- [ ] **Step 2:** Add the missing rows to "Hardware results", with "Not tested yet": Siri locked; the app stays armed for 30 minutes locked; armed mode comes back after a call; a turn goes on when the phone is locked; fold and unfold while armed; battery after one hour. The four T2 and T3 rows exist already.
- [ ] **Step 3:** Put "Stop the music before step 20" into the Milestone 3 check (parked ruling R41). Update the status text and the "Layout" section in `README.md` and `CLAUDE.md`, and the import rule for `MediaPlayer` and `AppIntents` in `CLAUDE.md`.
- [ ] **Step 4:** `make build && make test`. Commit `docs: add the milestone 4 hardware check`.

**Milestone 4 is done when** (from the plan): at least one trigger starts a turn while the phone is locked, a phone call during a turn does not break the app, and the results table is filled.
