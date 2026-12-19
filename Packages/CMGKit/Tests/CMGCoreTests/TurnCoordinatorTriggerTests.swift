import CMGCore
import Testing

/// Tests of `trigger(from:)`: what a trigger gets back, and the guard for triggers that do not use the
/// talk button, such as the App Intent or a tap on the glasses (ADR 0033).
// The time limit turns a test that waits forever into a failure.
@Suite(.timeLimit(.minutes(1)))
@MainActor
struct TurnCoordinatorTriggerTests {
    private let log = CallLog()
    private let ownership = AudioOwnership()
    private let transcriber: FakeTranscriber
    private let gateway: FakeGateway
    private let clock = TestClock()
    private let coordinator: TurnCoordinator

    init() {
        transcriber = FakeTranscriber(log: log)
        gateway = FakeGateway(log: log)
        coordinator = TurnCoordinator(
            voice: makeVoiceSession(
                log: log,
                session: FakeAudioSession(log: log, routeAfterActivation: .none),
                ownership: ownership
            ),
            cues: FakeCues(log: log),
            microphone: FakeMicrophonePermission(log: log),
            speech: FakeSpeechPermission(log: log),
            transcriber: transcriber,
            speaker: FakeSpeaker(log: log),
            gateway: gateway,
            clock: clock,
            locale: { "en-US" },
            sessionID: "session-1"
        )
    }

    /// Starts a turn and waits until the transcriber runs and the no-speech timer waits.
    private func startListening() async {
        coordinator.trigger()
        await waitUntil { transcriber.isTranscribing && clock.sleeperCount == 1 }
    }

    @Test func aTriggerInIdleIsAccepted() async {
        #expect(coordinator.lastTrigger == nil)

        #expect(coordinator.trigger(from: .appIntent) == .accepted)

        #expect(coordinator.state == .listening)
        #expect(coordinator.lastTrigger == TriggerRecord(kind: .appIntent, result: .accepted))
    }

    @Test func theTalkButtonIsTheDefaultKind() {
        coordinator.trigger()

        #expect(coordinator.lastTrigger == TriggerRecord(kind: .button, result: .accepted))
    }

    @Test func aTriggerWhileTheAudioCheckOwnsTheAudioIsRefused() {
        ownership.claim(.audioCheck)

        #expect(coordinator.trigger(from: .appIntent) == .audioInUse)

        #expect(coordinator.state == .idle)
        #expect(coordinator.lastTrigger == TriggerRecord(kind: .appIntent, result: .audioInUse))
        #expect(log.entries.isEmpty)
        #expect(ownership.owner == .audioCheck)
    }

    @Test func aTriggerWhileThinkingIsReportedAsIgnored() async {
        await startListening()
        transcriber.send(.final("Hello"))
        await waitUntil { coordinator.state == .thinking }

        #expect(coordinator.trigger(from: .mediaButton) == .ignoredWhileThinking)

        #expect(coordinator.state == .thinking)
        #expect(coordinator.lastTrigger == TriggerRecord(kind: .mediaButton, result: .ignoredWhileThinking))
    }

    @Test func aTurnThatIsStoppedBeforeTheSessionStartsReleasesTheAudio() async {
        coordinator.trigger()
        // The turn task has not run yet, so the session was never activated.
        coordinator.trigger()

        await waitUntil { coordinator.state == .idle }

        #expect(!log.entries.contains("activate(default)"))
        #expect(ownership.owner == nil)
    }

    @Test func theTurnReleasesTheAudioAfterItsCleanup() async {
        await startListening()
        #expect(ownership.owner == .voice)

        #expect(coordinator.trigger() == .accepted)

        await waitUntil { coordinator.state == .idle }
        #expect(log.entries.last == "deactivate")
        #expect(ownership.owner == nil)
    }
}
