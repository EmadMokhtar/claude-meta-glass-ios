import CMGCore
import Foundation
import Testing

/// Tests of the listening phase of `TurnCoordinator`: the rows of the "Turn state machine" table
/// in docs/PLAN.md that start in idle or listening, and the timers of "Speech to text".
// The time limit turns a test that waits forever into a failure.
@Suite(.timeLimit(.minutes(1)))
@MainActor
struct TurnCoordinatorListeningTests {
    /// The calls of a turn until the transcriber starts.
    private static let startCalls = ["permission", "speech-permission", "activate(default)", "cue(start)", "transcribe(en-US)"]

    private let log = CallLog()
    private let session: FakeAudioSession
    private let cues: FakeCues
    private let microphone: FakeMicrophonePermission
    private let speech: FakeSpeechPermission
    private let transcriber: FakeTranscriber
    private let speaker: FakeSpeaker
    private let gateway: FakeGateway
    private let clock = TestClock()
    private let coordinator: TurnCoordinator

    init() {
        session = FakeAudioSession(log: log, routeAfterActivation: .none)
        cues = FakeCues(log: log)
        microphone = FakeMicrophonePermission(log: log)
        speech = FakeSpeechPermission(log: log)
        transcriber = FakeTranscriber(log: log)
        speaker = FakeSpeaker(log: log)
        gateway = FakeGateway(log: log)
        coordinator = TurnCoordinator(
            session: session,
            cues: cues,
            microphone: microphone,
            speech: speech,
            transcriber: transcriber,
            speaker: speaker,
            gateway: gateway,
            clock: clock,
            locale: { "en-US" },
            sessionID: "session-1"
        )
    }

    /// Presses the talk button and waits until the transcriber runs and the no-speech timer waits.
    private func startListening() async {
        coordinator.trigger()
        await waitUntil { transcriber.isTranscribing && clock.sleeperCount == 1 }
    }

    /// Sends a partial text that differs from the last one, and waits until the coordinator
    /// has restarted its timers for it: the silence timer and the longest-sentence timer.
    private func hear(_ text: String) async {
        transcriber.send(.partial(text))
        await waitUntil { coordinator.transcript == text && clock.sleeperCount == 2 }
    }

    // MARK: idle + trigger

    @Test func triggerStartsListening() async {
        coordinator.trigger()

        // At once, so a second press cannot start a second turn.
        #expect(coordinator.state == .listening)
        #expect(coordinator.isBusy)
        await waitUntil { transcriber.isTranscribing }
        #expect(log.entries == Self.startCalls)
    }

    @Test func aNewTurnClearsTheLastOne() async {
        await startListening()
        await hear("What is")
        transcriber.fail(FakeAudioError(message: "recognition failed"))
        await waitUntil { coordinator.state == .idle }
        #expect(coordinator.failure != nil)

        coordinator.trigger()

        #expect(coordinator.failure == nil)
        #expect(coordinator.transcript == "")
        #expect(coordinator.answer == "")
        #expect(coordinator.timings == TurnTimings())
    }

    @Test func theLimitsOfThePlan() {
        #expect(ListeningLimits.plan.silence == .milliseconds(1_200))
        #expect(ListeningLimits.plan.longestSentence == .seconds(30))
        #expect(ListeningLimits.plan.noSpeech == .seconds(6))
    }

    // MARK: listening + final text

    @Test func silenceAfterTheWordsSendsTheQuestion() async {
        await startListening()
        await hear("What is")

        clock.advance(by: .milliseconds(1_199))
        // No timer has fired.
        #expect(clock.sleeperCount == 2)

        clock.advance(by: .milliseconds(1))
        await waitUntil { coordinator.state == .thinking }
        #expect(log.entries == Self.startCalls + ["transcriber.cancel", "cue(confirm)", "startTurn(What is)"])
        #expect(gateway.requests == [TurnRequest(sessionID: "session-1", text: "What is", locale: "en-US")])
        // Every timer has stopped.
        #expect(clock.sleeperCount == 0)
    }

    @Test func aChangedPartialRestartsTheSilenceTimer() async {
        await startListening()
        await hear("What")
        clock.advance(by: .seconds(1))
        await hear("What is")

        clock.advance(by: .seconds(1))
        // 2 s after "What", but only 1 s after "What is".
        #expect(clock.sleeperCount == 2)
        #expect(coordinator.state == .listening)

        clock.advance(by: .milliseconds(200))
        await waitUntil { coordinator.state == .thinking }
        #expect(gateway.requests.map(\.text) == ["What is"])
    }

    @Test func anUnchangedPartialDoesNotRestartTheSilenceTimer() async {
        await startListening()
        await hear("What is")
        clock.advance(by: .seconds(1))
        transcriber.send(.partial("What is"))
        await settle()

        clock.advance(by: .milliseconds(200))

        await waitUntil { coordinator.state == .thinking }
        #expect(gateway.requests.map(\.text) == ["What is"])
    }

    @Test func aFinalTextEndsListeningAtOnce() async {
        await startListening()
        await hear("Hel")

        transcriber.send(.final("Hello"))

        await waitUntil { coordinator.state == .thinking }
        #expect(coordinator.transcript == "Hello")
        #expect(log.entries == Self.startCalls + ["transcriber.cancel", "cue(confirm)", "startTurn(Hello)"])
        #expect(gateway.requests.map(\.text) == ["Hello"])
        #expect(clock.sleeperCount == 0)
    }

    @Test func thirtySecondsOfWordsEndListening() async {
        await startListening()
        // The 30 s count from the first words, not from the start of listening.
        clock.advance(by: .seconds(5))

        var text = ""
        for second in 1...30 {
            text = (1...second).map { "word\($0)" }.joined(separator: " ")
            await hear(text)
            clock.advance(by: .seconds(1))
        }

        await waitUntil { coordinator.state == .thinking }
        #expect(gateway.requests.map(\.text) == [text])
    }

    @Test func theEndOfTheTranscriptStreamSendsTheTextSoFar() async {
        await startListening()
        await hear("What is")

        transcriber.finish()

        await waitUntil { coordinator.state == .thinking }
        #expect(gateway.requests.map(\.text) == ["What is"])
    }

    @Test func theQuestionIsTrimmed() async {
        await startListening()

        transcriber.send(.final("  Hello \n"))

        await waitUntil { coordinator.state == .thinking }
        #expect(gateway.requests.map(\.text) == ["Hello"])
    }

    @Test func theEndOfSpeechIsMeasuredFromTheTrigger() async {
        await startListening()
        #expect(coordinator.timings == TurnTimings())
        clock.advance(by: .seconds(2))
        await hear("What is")

        clock.advance(by: .milliseconds(1_200))

        await waitUntil { coordinator.state == .thinking }
        // The clock started at 100 s. A time not measured from the trigger would be 103.2 s.
        #expect(coordinator.timings == TurnTimings(endOfSpeech: .milliseconds(3_200)))
    }

    @Test func everyTurnUsesTheSessionIDOfTheCoordinator() async {
        let coordinator = TurnCoordinator(
            session: session,
            cues: cues,
            microphone: microphone,
            speech: speech,
            transcriber: transcriber,
            speaker: speaker,
            gateway: gateway,
            clock: clock,
            locale: { "en-US" }
        )
        for question in ["One", "Two"] {
            coordinator.trigger()
            await waitUntil { transcriber.isTranscribing }
            transcriber.send(.final(question))
            await waitUntil { coordinator.state == .thinking }
            gateway.finish()
            await waitUntil { coordinator.state == .idle }
        }

        let ids = gateway.requests.map(\.sessionID)
        #expect(ids.count == 2)
        #expect(Set(ids).count == 1)
        #expect(UUID(uuidString: ids[0]) != nil)
    }

    // MARK: listening + no text

    @Test func sixSecondsWithoutWordsEndTheTurn() async {
        await startListening()

        clock.advance(by: .milliseconds(5_999))
        #expect(clock.sleeperCount == 1)
        clock.advance(by: .milliseconds(1))

        await waitUntil { coordinator.state == .idle }
        #expect(log.entries == Self.startCalls + ["transcriber.cancel", "cue(end)", "cue.stop", "deactivate"])
        #expect(gateway.requests.isEmpty)
        #expect(coordinator.failure == nil)
    }

    @Test func anEmptyFinalTextSendsNothing() async {
        await startListening()

        transcriber.send(.final("  "))

        await waitUntil { coordinator.state == .idle }
        #expect(log.entries == Self.startCalls + ["transcriber.cancel", "cue(end)", "cue.stop", "deactivate"])
        #expect(gateway.requests.isEmpty)
    }

    // MARK: listening + trigger

    @Test func triggerWhileListeningCancelsTheTurn() async {
        await startListening()
        await hear("What is")

        coordinator.trigger()

        await waitUntil { coordinator.state == .idle }
        #expect(log.entries == Self.startCalls + ["transcriber.cancel", "cue.stop", "deactivate"])
        #expect(gateway.requests.isEmpty)
        #expect(clock.sleeperCount == 0)
    }

    @Test func triggerBeforeTheTranscriberStartsCancelsTheTurn() async {
        let gate = Gate()
        session.activationGate = gate
        coordinator.trigger()
        await waitUntil { gate.isWaiting }

        coordinator.trigger()
        gate.open()

        await waitUntil { coordinator.state == .idle }
        #expect(log.entries == ["permission", "speech-permission", "activate(default)", "cue.stop", "deactivate"])
    }

    // MARK: Failures

    @Test func deniedSpeechRecognitionIsSpoken() async {
        speech.granted = false
        let gate = Gate()
        speaker.finishGate = gate
        coordinator.trigger()

        await waitUntil { gate.isWaiting }
        // The session stays active until the sentence has been spoken.
        #expect(log.entries == [
            "permission",
            "speech-permission",
            "activate(default)",
            "speak(\(TurnFailure.speechDenied.spokenSentence))",
            "speaker.wait",
        ])

        gate.open()
        await waitUntil { coordinator.state == .idle }
        #expect(log.entries.suffix(2) == ["cue.stop", "deactivate"])
        #expect(coordinator.failure == .speechDenied)
        #expect(gateway.requests.isEmpty)
    }

    @Test func deniedMicrophoneIsSpoken() async {
        microphone.granted = false

        coordinator.trigger()

        await waitUntil { coordinator.state == .idle }
        #expect(log.entries == [
            "permission",
            "activate(default)",
            "speak(\(TurnFailure.microphoneDenied.spokenSentence))",
            "speaker.wait",
            "cue.stop",
            "deactivate",
        ])
        #expect(coordinator.failure == .microphoneDenied)
    }

    @Test func aTranscriberErrorIsSpoken() async {
        let error = FakeAudioError(message: "recognition failed")
        let failure = TurnFailure.transcriber(String(describing: error))
        await startListening()

        transcriber.fail(error)

        await waitUntil { coordinator.state == .idle }
        #expect(log.entries == Self.startCalls + [
            "transcriber.cancel",
            "speak(\(failure.spokenSentence))",
            "speaker.wait",
            "cue.stop",
            "deactivate",
        ])
        #expect(coordinator.failure == failure)
        #expect(gateway.requests.isEmpty)
    }

    @Test func aSessionThatCannotStartEndsTheTurn() async {
        let error = FakeAudioError(message: "session refused")
        session.activationError = error

        coordinator.trigger()

        await waitUntil { coordinator.state == .idle }
        // Nothing can be spoken without an active session.
        #expect(log.entries == ["permission", "speech-permission", "activate(default)"])
        #expect(coordinator.failure == .audio(String(describing: error)))
    }

    // MARK: thinking (until the answer is spoken, the turn ends with the answer stream)

    @Test func triggerWhileThinkingDoesNothing() async {
        await startListening()
        transcriber.send(.final("Hello"))
        await waitUntil { coordinator.state == .thinking }
        let entries = log.entries

        coordinator.trigger()
        await settle()

        #expect(coordinator.state == .thinking)
        #expect(log.entries == entries)
    }

    @Test func theTurnEndsWhenTheAnswerStreamEnds() async {
        await startListening()
        transcriber.send(.final("Hello"))
        await waitUntil { coordinator.state == .thinking }
        gateway.send(.delta("Hi"))
        await settle()
        #expect(coordinator.state == .thinking)

        gateway.finish()

        await waitUntil { coordinator.state == .idle }
        #expect(log.entries.suffix(3) == ["startTurn(Hello)", "cue.stop", "deactivate"])
    }

    @Test func theTurnEndsWhenTheAnswerStreamFails() async {
        await startListening()
        transcriber.send(.final("Hello"))
        await waitUntil { coordinator.state == .thinking }

        gateway.finish(throwing: GatewayError(code: .unreachable, message: "offline"))

        await waitUntil { coordinator.state == .idle }
        #expect(log.entries.suffix(3) == ["startTurn(Hello)", "cue.stop", "deactivate"])
    }

    // MARK: Audio session

    @Test func observingTheSessionEndsWhenCancelled() async {
        let observer = Task { await coordinator.observeAudioSession() }

        observer.cancel()

        // The suite's time limit fails the test if this never returns.
        await observer.value
    }
}
