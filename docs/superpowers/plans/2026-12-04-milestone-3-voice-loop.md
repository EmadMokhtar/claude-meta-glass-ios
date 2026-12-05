# Milestone 3: Voice Loop Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Press a button, ask a question with your voice, and hear Claude's answer in the glasses, with follow-up questions, barge-in and the four time values.

**Architecture:** `TurnCoordinator` (CMGCore) is the state machine from "Turn state machine" in `docs/PLAN.md`. It talks only to protocols: the audio session and cues from Milestone 2, plus new `Transcriber`, `Speaker` and `GatewayClient` protocols. CMGSpeech implements the transcriber (`SFSpeechRecognizer`, fed from the shared engine's input tap) and the speaker (`AVSpeechSynthesizer`). CMGGateway implements the HTTP client with its own SSE parser over `URLSession` bytes. Timers (silence, longest sentence, no speech) run in the coordinator on an injected clock, so tests control time.

**Tech Stack:** Swift 6, SwiftUI, Speech, AVFAudio, URLSession, Security (Keychain), Swift Testing.

**Spec:** `docs/PLAN.md` ("Turn state machine", "Speech to text", "Text to speech", "Screens", "Milestone 3"), and the gateway contract `api/openapi.yaml` version 0.2.0 in `EmadMokhtar/claude-meta-glass-gateway`.

## Global Constraints

- Swift 6 language mode, strict concurrency. iOS 17.2 deployment target. UI code on `@MainActor`.
- No force unwrap (`!`) outside tests.
- Only `CMGAudio` and `CMGSpeech` import `AVFoundation`, `AVFAudio` or `Speech`. `CMGCore` imports none of them.
- Every external part sits behind a protocol in `CMGCore`; tests use fakes.
- The app keeps no conversation history, only a session ID. The gateway token lives only in the Keychain.
- New tests use Swift Testing (`import Testing`, `@Test`, `#expect`).
- Silence before the text counts as final: 1.2 s. Longest sentence: 30 s. No speech at all: 6 s.
- Sentence chunker: emit at `.`, `?`, `!`, `؟` or a line break, once at least 12 characters are collected; emit the rest at the end of the stream. Remove `*`, `#` and backticks before speaking.
- SSE events: `turn` `{"turn_id"}`, `delta` `{"text"}`, `done` `{"stop_reason","usage","timing_ms"}`, `error` `{"code","message"}`; `:` lines are comments; unknown events are ignored. 4xx answers carry a JSON `{"code","message"}` body.
- Request: `POST /v1/turns`, `Authorization: Bearer <token>`, body `{"session_id","text","locale"}`.
- Every decision gets an ADR in `docs/adr/` in the same commit. Conventional Commits.
- Run `make build` and `make test` before a task counts as done.

## Review Focus

1. Gateway not reachable (wrong address, Mac asleep): the user hears "I can't reach the gateway." and the app returns to idle. Test in Task 6.
2. Wrong token: 401 becomes "The gateway token is wrong. Check it in Settings." Test in Tasks 4 and 6.
3. Only noise, or an empty final text: no request is sent (the gateway rejects empty text); the end cue plays and the app goes idle. Test in Task 5.
4. A `done` with no text at all (for example a refusal): the app must not stay in `thinking`; it goes back to listening. Test in Task 6.
5. Gateway address typed without `http://`, or with a trailing slash: it still works. Test in Task 4.

---

## File Structure

```text
Packages/CMGKit/Sources/
├── CMGCore/
│   ├── GatewayModels.swift        TurnRequest, TurnEvent, TurnSummary, GatewayError
│   ├── VoiceInterfaces.swift      TranscriptUpdate, Transcriber, Speaker, GatewayClient, SpeechPermission, TurnClock
│   ├── TurnFailure.swift          why a turn failed, and its spoken sentence
│   ├── TurnTimings.swift          the four time values
│   ├── GatewayConfiguration.swift address and token, address normalising
│   ├── AppSettings.swift          SettingsStore (UserDefaults) and TokenStore protocol
│   ├── SentenceChunker.swift      sentences from text pieces, plus cleaning (pure Swift, used by the coordinator)
│   └── TurnCoordinator.swift      the state machine
├── CMGSpeech/
│   ├── SystemTranscriber.swift    SFSpeechRecognizer fed from the engine tap
│   ├── SystemSpeaker.swift        AVSpeechSynthesizer
│   └── SpeechRecognitionPermission.swift
├── CMGGateway/
│   ├── SSEParser.swift
│   ├── HTTPGatewayClient.swift
│   └── KeychainTokenStore.swift
└── CMGAudio/AudioEngineController.swift   + startInputTap / stopInputTap, CuePlaying.stop
ClaudeMetaGlass/
├── ClaudeMetaGlassApp.swift       composition
├── Info.plist                     speech, local network, ATS keys
└── Views/ HomeView, TalkSection (new), SettingsView (new), AudioCheckSection
Tests: CMGCoreTests (+TestClock, VoiceFakes), CMGGatewayTests (new)
```

`Package.swift`: `CMGSpeech` depends on `CMGAudio` (Task 9); add the test target `CMGGatewayTests` (Task 3). `project.yml`: add it to the scheme's test targets.

---

### Task 1: Core voice models, interfaces and failure sentences

**Files:** Create `CMGCore/GatewayModels.swift`, `CMGCore/VoiceInterfaces.swift`, `CMGCore/TurnFailure.swift`, `CMGCore/TurnTimings.swift`. Modify `CMGCore/AudioInterfaces.swift` (add `func stop()` to `CuePlaying`), `CMGAudio/AudioEngineController.swift` (already has `stop()`), test fake `FakeCues` (add `stop()`). Test: `CMGCoreTests/TurnFailureTests.swift`, `CMGCoreTests/TurnTimingsTests.swift`.

**Interfaces (Produces):**
```swift
public struct TurnRequest: Sendable, Equatable, Encodable { public let sessionID: String; public let text: String; public let locale: String }  // JSON keys session_id, text, locale
public struct TurnSummary: Sendable, Equatable { public let stopReason: String; public let firstTokenMilliseconds: Int?; public let totalMilliseconds: Int }
public enum TurnEvent: Sendable, Equatable { case turnStarted(id: String), delta(String), done(TurnSummary), failed(GatewayError) }
public struct GatewayError: Error, Sendable, Equatable {
    public enum Code: String, Sendable { case unauthorized, badRequest = "bad_request", payloadTooLarge = "payload_too_large", sessionBusy = "session_busy", upstreamOverloaded = "upstream_overloaded", upstreamError = "upstream_error", timeout, unreachable, notConfigured = "not_configured", invalidResponse = "invalid_response", unknown }
    public let code: Code; public let message: String
}
public enum TranscriptUpdate: Sendable, Equatable { case partial(String), final(String) }
@MainActor public protocol Transcriber: AnyObject { func transcribe(locale: String) -> AsyncThrowingStream<TranscriptUpdate, any Error>; func cancel() }
@MainActor public protocol Speaker: AnyObject { var onSentenceStarted: (@MainActor () -> Void)? { get set }; func enqueue(_ sentence: String); func waitUntilFinished() async; func stopNow() }
public protocol GatewayClient: Sendable { func startTurn(_ request: TurnRequest) -> AsyncThrowingStream<TurnEvent, any Error>; func checkHealth() async -> Bool }
public protocol SpeechPermission: Sendable { func request() async -> Bool }
public protocol TurnClock: Sendable { func now() -> Duration; func sleep(for duration: Duration) async throws }
public struct SystemTurnClock: TurnClock  // ContinuousClock based
public enum TurnFailure: Sendable, Equatable { case gateway(GatewayError), microphoneDenied, speechDenied, transcriber(String), audio(String); public var spokenSentence: String }
public struct TurnTimings: Sendable, Equatable { public var endOfSpeech, firstText, firstSound: Duration?  /* since the trigger */; public var speechToFirstSound: Duration? }
```

- [ ] **Step 1: Failing tests.** `TurnFailureTests`: `.gateway(code: .unreachable)` → "I can't reach the gateway."; `.unauthorized` → "The gateway token is wrong. Check it in Settings."; `.notConfigured` → "Set the gateway address and token in Settings first."; `.timeout` → "The gateway took too long to answer."; `.sessionBusy` → "I'm still busy with the last question. Try again in a moment."; `.upstreamOverloaded` → "Claude is busy right now. Try again in a moment."; every other code → "Something went wrong. Please try again."; `.speechDenied` → "Speech recognition is not allowed. Allow it in Settings."; `.microphoneDenied` → "The microphone is not allowed. Allow it in Settings.". `GatewayError.Code(rawValue: "no_such_code")` is nil, and `GatewayError(code: "no_such_code", message:)` maps to `.unknown`. `TurnTimingsTests`: `speechToFirstSound` = `firstSound - endOfSpeech`, nil when either is nil.
- [ ] **Step 2:** `make test-kit` fails to compile.
- [ ] **Step 3:** Implement the files above. `GatewayError.init(code raw: String, message:)` maps unknown strings to `.unknown`.
- [ ] **Step 4:** `make test-kit` passes.
- [ ] **Step 5:** Commit `feat(core): add the voice turn models and protocols`.

### Task 2: Sentence chunker

**Files:** Create `CMGCore/SentenceChunker.swift`, `Tests/CMGCoreTests/SentenceChunkerTests.swift`. ADR `0018-sentence-boundary-rules.md` (also records that the chunker lives in `CMGCore`, not `CMGSpeech` as `CLAUDE.md` lists, because the coordinator needs it and it uses no speech framework).

**Interfaces (Produces):** `public struct SentenceChunker { public init(minimumLength: Int = 12); public mutating func append(_ text: String) -> [String]; public mutating func finish() -> [String] }`

Boundary rule (not determined by the tests alone): `?`, `!` and `.` end a sentence only when the next character is white space or the stream ends, so `3.5` never splits; the word before a `.` is not an end when it is one of `e.g.`, `i.e.`, `etc.`, `mr.`, `mrs.`, `ms.`, `dr.`, `vs.` (case-insensitive); `؟` and a line break always end a sentence. A sentence shorter than 12 characters joins the next one. Output is trimmed, with `*`, `#` and backticks removed, and never empty.

- [ ] **Step 1: Failing tests:** `"Hello there. How are you today?"` in one piece, then `finish()` → `["Hello there.", "How are you today?"]` ("Hello there." is exactly 12 characters). `"It costs 3.5 euros. Pay now please."` → first sentence `"It costs 3.5 euros."`. `"Use a tool, e.g. a hammer, for this job. Then rest."` → first sentence keeps `e.g.`. `"Hi. Hello there, friend."` → `["Hi. Hello there, friend."]` (joined, short). Pieces `"The answer is"`, `" 42. Next"` → `["The answer is 42."]` after the second piece. `"هل أنت بخير؟ نعم"` → first sentence ends at `؟`. A 400-character text with no end mark → nothing from `append`, one sentence from `finish()`. `"**Bold** and `code` here, okay."` → `"Bold and code here, okay."`. `"Line one is here\nLine two"` → `"Line one is here"` at the break.
- [ ] **Step 2:** Run: fails to compile.
- [ ] **Step 3:** Implement with the rule above.
- [ ] **Step 4:** Run: passes.
- [ ] **Step 5:** Commit `feat(core): add the sentence chunker` with ADR 0018.

### Task 3: SSE parser

**Files:** Create `CMGGateway/SSEParser.swift`, `Tests/CMGGatewayTests/SSEParserTests.swift`; modify `Package.swift`, `project.yml`.

**Interfaces (Produces):** `public struct SSEMessage: Sendable, Equatable { public let event: String; public let data: String }`, `public struct SSEParser { public init(); public mutating func feed<S: Sequence>(_ bytes: S) -> [SSEMessage] where S.Element == UInt8; public mutating func finish() -> [SSEMessage] }`

Rules: lines end at `\n`, `\r\n` or `\r`; decode UTF-8 per complete line (a multi-byte character may be split between chunks); `:` lines are ignored; `field: value` drops one leading space; several `data` lines join with `\n`; an empty line dispatches when data was seen; the default event is `message`; unknown fields are ignored.

- [ ] **Step 1: Failing tests:** the contract example stream gives four messages; an event split in the middle of `data:` over two `feed` calls; `"é"` split between its two bytes; two `data` lines → `"a\nb"`; a `: keep-alive` line gives nothing; an unknown event name is passed through as is; `\r\n` line ends.
- [ ] **Step 2–4:** fail, implement, pass.
- [ ] **Step 5:** Commit `feat(gateway): add the server-sent events parser`.

### Task 4: HTTP gateway client and configuration

**Files:** Create `CMGCore/GatewayConfiguration.swift`, `CMGGateway/HTTPGatewayClient.swift`, `Tests/CMGGatewayTests/HTTPGatewayClientTests.swift`, `Tests/CMGGatewayTests/StubURLProtocol.swift`, `Tests/CMGCoreTests/GatewayConfigurationTests.swift`. ADR `0019-gateway-configuration-read-per-request.md`.

**Interfaces (Produces):**
```swift
public struct GatewayConfiguration: Sendable, Equatable { public let baseURL: URL; public let token: String
    public init?(address: String, token: String) }   // trims; adds "http://" when no scheme; drops a trailing "/"; nil for an empty token, no host, or a scheme other than http/https
public final class HTTPGatewayClient: GatewayClient { public init(configuration: @escaping @Sendable () -> GatewayConfiguration?, session: URLSession = .shared) }
```
Status 200 → parse SSE into `TurnEvent` (`turn`, `delta`, `done`, `error`; others ignored; bad JSON → `GatewayError(.invalidResponse)`). Other status → decode the JSON error body, else `.unauthorized` for 401 and `.invalidResponse` otherwise. `URLError.timedOut` → `.timeout`; `URLError.cancelled` → `CancellationError`; other `URLError` → `.unreachable`. No configuration → `.notConfigured`. `checkHealth()` is `GET /healthz` == 200.

- [ ] **Step 1: Failing tests.** Configuration: `"192.168.1.5:8080"` → `http://192.168.1.5:8080`; `"http://mac.local:8080/"` → no trailing slash; `"ftp://x"` → nil; empty token → nil. Client (stub protocol): request has method POST, path `/v1/turns`, header `Authorization: Bearer t`, JSON body keys `session_id`, `text`, `locale`; a 200 SSE body in three chunks gives `[.turnStarted("turn_1"), .delta("Hi"), .delta(" there."), .done(...)]`; a 401 JSON body → `GatewayError(.unauthorized)`; a 409 body → `.sessionBusy`; an SSE `error` event → `.failed(GatewayError(.upstreamOverloaded))`; a connection error → `.unreachable`; no configuration → `.notConfigured`; `checkHealth()` true on 200, false on 500.
- [ ] **Step 2–4:** fail, implement, pass.
- [ ] **Step 5:** Commit `feat(gateway): add the http client for turns and health` with ADR 0019.

### Task 5: TurnCoordinator, listening

**Files:** Create `CMGCore/TurnCoordinator.swift`, `Tests/CMGCoreTests/TestClock.swift`, `Tests/CMGCoreTests/Fakes/VoiceFakes.swift`, `Tests/CMGCoreTests/TurnCoordinatorListeningTests.swift`. ADRs `0020-timers-in-the-coordinator.md`, `0021-session-id-per-launch.md`.

**Interfaces (Produces):**
```swift
@MainActor @Observable public final class TurnCoordinator {
    public init(session: any AudioSessionManaging, cues: any CuePlaying, microphone: any MicrophonePermission, speech: any SpeechPermission,
                transcriber: any Transcriber, speaker: any Speaker, gateway: any GatewayClient, clock: any TurnClock,
                locale: @escaping @MainActor () -> String, sessionID: String = UUID().uuidString, timing: TurnTiming = .plan)
    public private(set) var state: TurnState; var transcript: String; var answer: String; var timings: TurnTimings?; var failure: TurnFailure?
    public var isBusy: Bool { state != .idle }
    public func trigger()                    // the talk button
    public func observeAudioSession() async  // until cancelled
}
public struct TurnTiming: Sendable { public var silence: Duration; public var longestSentence: Duration; public var noSpeech: Duration; public static let plan = TurnTiming(silence: .milliseconds(1200), longestSentence: .seconds(30), noSpeech: .seconds(6)) }
```
`TestClock` (tests): `now()` and `sleep(for:)` against a manual time; `advance(by:)` wakes sleepers whose deadline passed; cancellation throws `CancellationError`.

- [ ] **Step 1: Failing tests** (one per table row, plus timers): idle + trigger → `listening`, log `permissions, activate(default), cue(start), transcribe(en-US)`; partial "What is" then 1.2 s with no change → `thinking`, `cue(confirm)`, request text "What is"; a changed partial restarts the 1.2 s; `.final("Hello")` → `thinking` at once; 30 s of changing partials → final; no partial for 6 s → `idle`, `cue(end)`, `stop`, `deactivate`; listening + trigger → `idle`, transcriber cancelled, no request; empty final text → `idle`, no request; denied speech permission → `idle`, failure `.speechDenied` spoken.
- [ ] **Step 2–4:** fail, implement, pass. Implementation: one turn `Task`; listening merges transcript updates and timer events (silence, longest sentence, no speech) into one stream; each changed partial restarts the silence timer.
- [ ] **Step 5:** Commit `feat(core): add the turn coordinator listening phase` with ADRs 0020, 0021.

### Task 6: TurnCoordinator, thinking and speaking

**Files:** Modify `TurnCoordinator.swift`; test `TurnCoordinatorSpeakingTests.swift`. ADR `0022-trigger-while-thinking.md` (the table has no row: the trigger is ignored while thinking) and `0023-start-cue-for-follow-up.md`.

**Interfaces:** Consumes `SentenceChunker` (Task 2) and `TurnFailure.spokenSentence` (Task 1).

- [ ] **Step 1: Failing tests:** deltas "Hello there, how are" + " you today? I am" → `speaking` with sentence 1 enqueued; `done` flushes "I am…" rest; after the speaker finishes → `listening` again with `cue(start)`; `done` with no deltas → `listening`; speaking + trigger → `stopNow`, stream cancelled, `listening`; `.failed(.unreachable)` and a thrown error → speaker gets "I can't reach the gateway.", then `idle`; 401 → token sentence; timings: endOfSpeech, firstText, firstSound set from the test clock.
- [ ] **Step 2–4:** fail, implement, pass.
- [ ] **Step 5:** Commit `feat(core): add thinking and speaking to the turn coordinator` with ADRs 0022, 0023.

### Task 7: TurnCoordinator, interruptions

**Files:** Modify `TurnCoordinator.swift`; test `TurnCoordinatorInterruptionTests.swift`.

- [ ] **Step 1: Failing tests:** in each of listening, thinking and speaking, `.interruptionBegan` → `idle`, transcriber cancelled, speaker stopped, stream cancelled, `deactivate` not required (iOS already did it); `.routeChanged(_, .oldDeviceUnavailable)` → `idle` with `deactivate`; `.newDeviceAvailable` changes nothing.
- [ ] **Step 2–5:** fail, implement, pass, commit `feat(core): stop the turn on interruptions and lost routes`.

### Task 8: Settings and token store

**Files:** Create `CMGCore/AppSettings.swift`, `CMGGateway/KeychainTokenStore.swift`, test `SettingsStoreTests.swift`.

**Interfaces:** `public protocol TokenStore: Sendable { func load() -> String?; func save(_ token: String) throws; func delete() throws }`; `public final class SettingsStore: Sendable { public init(defaults: UserDefaults); public var gatewayAddress: String; public var localeIdentifier: String /* default Locale.current.identifier(.bcp47) */ }`; `public struct KeychainTokenStore: TokenStore` (service `ClaudeMetaGlass`, account `gateway-token`, `kSecAttrAccessibleAfterFirstUnlock`).

- [ ] **Step 1:** Tests with `UserDefaults(suiteName:)`: defaults, round trip. Keychain is checked by hand (test runners may lack the Keychain entitlement).
- [ ] **Step 2–5:** fail, implement, pass, commit `feat: add settings and keychain token store`.

### Task 9: System transcriber and speaker

**Files:** Create `CMGSpeech/SystemTranscriber.swift`, `CMGSpeech/SystemSpeaker.swift`, `CMGSpeech/SpeechRecognitionPermission.swift`; modify `Package.swift` (`CMGSpeech` depends on `CMGAudio`) and `CMGAudio/AudioEngineController.swift`: `public func startInputTap(_ consumer: @escaping @Sendable (AVAudioPCMBuffer) -> Void) throws`, `public func stopInputTap()`. ADR `0024-shared-engine-no-speech-symbol-sentences-speaker-bookkeeping.md`.

Transcriber: `SFSpeechRecognizer(locale:)`, `SFSpeechAudioBufferRecognitionRequest` with `shouldReportPartialResults = true`, `addsPunctuation = true`, `requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition`; the tap appends buffers. Speaker: `AVSpeechSynthesizer`, voice `AVSpeechSynthesisVoice(language: locale)`, `stopSpeaking(at: .immediate)`. No unit tests (real recognizer and voice); checked on the simulator and the phone.

- [ ] **Steps:** implement, `make build`, commit `feat(speech): add the system transcriber and speaker` with ADR 0024.

### Task 10: Home and Settings screens

**Files:** Create `Views/TalkSection.swift`, `Views/SettingsView.swift`; modify `HomeView.swift`, `ClaudeMetaGlassApp.swift`, `Info.plist` (`NSSpeechRecognitionUsageDescription`, `NSAppTransportSecurity`/`NSAllowsLocalNetworking`, `NSLocalNetworkUsageDescription`). ADR `0025-local-network-key-in-milestone-3.md`.

Home: gateway status line (`checkHealth`), large talk button (label from state), live transcript, answer text, the four time values, the audio check below it; audio check and talk button disable each other while busy. Settings: gateway address, token (saved to the Keychain), language (from `SFSpeechRecognizer.supportedLocales()` via CMGSpeech).

- [ ] **Steps:** implement, `make build`, simulator check against a local stub gateway script, commit `feat(app): add the talk button and the settings screen` with ADR 0025.

### Task 11: Docs and hardware check

**Files:** `README.md` (Milestone 3 hardware check and time table), `CLAUDE.md` status.

- [ ] **Steps:** write the check from "Done when" in the plan, `make build`, `make test`, commit `docs: add the milestone 3 hardware check`.
