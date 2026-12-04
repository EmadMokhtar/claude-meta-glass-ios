import Foundation
import Observation

/// The time limits of the listening phase. See "Speech to text" in docs/PLAN.md.
public struct ListeningLimits: Sendable {
    /// When the text has not changed for this long, it counts as the final text.
    public var silence: Duration
    /// The longest question, counted from the first words. Then the text counts as final.
    public var longestSentence: Duration
    /// When the user says nothing for this long after listening starts, the turn ends.
    public var noSpeech: Duration

    public init(silence: Duration, longestSentence: Duration, noSpeech: Duration) {
        self.silence = silence
        self.longestSentence = longestSentence
        self.noSpeech = noSpeech
    }

    /// The values of the plan: 1.2 s of silence, 30 s for the longest sentence, 6 s with no speech.
    public static let plan = ListeningLimits(silence: .milliseconds(1200), longestSentence: .seconds(30), noSpeech: .seconds(6))
}

/// The state machine of a conversation turn. See "Turn state machine" in docs/PLAN.md.
///
/// One turn runs at a time, in one task that the coordinator owns. Cancelling that task
/// stops everything the turn does. The turn activates the audio session when it starts and
/// deactivates it when it ends (the plan's "on demand" mode).
///
/// The timers of the listening phase run here, on the injected clock, and not in the
/// transcriber (ADR 0020). Every turn sends the same session ID (ADR 0021).
@MainActor
@Observable
public final class TurnCoordinator {
    public private(set) var state: TurnState = .idle
    /// What the user said in this turn, as the recogniser heard it.
    public private(set) var transcript = ""
    /// The text of the answer in this turn.
    public private(set) var answer = ""
    /// The times of this turn. Nil before the first turn.
    public private(set) var timings: TurnTimings?
    /// Why the last turn failed. Nil while a turn runs and after a turn without failure.
    public private(set) var failure: TurnFailure?

    /// True while a turn runs.
    public var isBusy: Bool {
        state != .idle
    }

    @ObservationIgnored private let session: any AudioSessionManaging
    @ObservationIgnored private let cues: any CuePlaying
    @ObservationIgnored private let microphone: any MicrophonePermission
    @ObservationIgnored private let speech: any SpeechPermission
    @ObservationIgnored private let transcriber: any Transcriber
    @ObservationIgnored private let speaker: any Speaker
    @ObservationIgnored private let gateway: any GatewayClient
    @ObservationIgnored private let clock: any TurnClock
    @ObservationIgnored private let currentLocale: @MainActor () -> String
    @ObservationIgnored private let sessionID: String
    @ObservationIgnored private let limits: ListeningLimits
    @ObservationIgnored private var turnTask: Task<Void, Never>?
    /// The clock time of the trigger. Every value in `timings` is measured from it.
    @ObservationIgnored private var turnStart: Duration = .zero

    /// Creates the coordinator. The app creates one per launch.
    ///
    /// - Parameters:
    ///   - locale: Returns the language for speech recognition and for the gateway, for example `en-US`.
    ///     The coordinator reads it once per question.
    ///   - sessionID: The conversation ID for the gateway. Every turn of this coordinator uses it (ADR 0021).
    ///   - limits: The time limits of the listening phase.
    public init(
        session: any AudioSessionManaging,
        cues: any CuePlaying,
        microphone: any MicrophonePermission,
        speech: any SpeechPermission,
        transcriber: any Transcriber,
        speaker: any Speaker,
        gateway: any GatewayClient,
        clock: any TurnClock,
        locale: @escaping @MainActor () -> String,
        sessionID: String = UUID().uuidString,
        limits: ListeningLimits = .plan
    ) {
        self.session = session
        self.cues = cues
        self.microphone = microphone
        self.speech = speech
        self.transcriber = transcriber
        self.speaker = speaker
        self.gateway = gateway
        self.clock = clock
        currentLocale = locale
        self.sessionID = sessionID
        self.limits = limits
    }

    /// The talk button. In idle it starts a turn. While listening it cancels the turn.
    public func trigger() {
        switch state {
        case .idle:
            startTurn()
        case .listening:
            // The turn task cleans up and goes back to idle.
            turnTask?.cancel()
        case .thinking, .capturing, .speaking:
            // The table has no row for a trigger while thinking. Barge-in while speaking
            // comes with the speaking phase.
            break
        }
    }

    /// Reads the route changes and interruptions of the audio session until the calling task
    /// is cancelled. Start it once, for example in `.task`.
    public func observeAudioSession() async {
        for await _ in session.events {
            // Task 7 stops the turn here on an interruption or a lost route.
        }
    }

    // MARK: The turn

    private func startTurn() {
        // The state changes at once, so a second press cannot start a second turn.
        state = .listening
        transcript = ""
        answer = ""
        failure = nil
        timings = TurnTimings()
        turnStart = clock.now()
        // The task body starts only after this method returns, so `turnTask` is set first.
        turnTask = Task { await runTurn() }
    }

    private func runTurn() async {
        let failure = await runTurnSteps()
        self.failure = failure
        state = .idle
        turnTask = nil
    }

    /// Runs the turn and releases the session. Returns why the turn failed, or nil.
    private func runTurnSteps() async -> TurnFailure? {
        let deniedPermission = await missingPermission()
        guard !Task.isCancelled else {
            return nil
        }
        do {
            _ = try await session.activate(mode: .standard)
        } catch {
            // The session is not active, so nothing can be spoken.
            return deniedPermission ?? .audio(String(describing: error))
        }

        let failure: TurnFailure?
        if let deniedPermission {
            // The user wears the glasses and may not look at the phone, so the failure is spoken.
            await speak(deniedPermission.spokenSentence)
            failure = deniedPermission
        } else {
            failure = await listenAndSend()
        }

        // The engine stops before the session is released (ADR 0014).
        cues.stop()
        // When iOS refuses, the session stays active. The next turn activates it again and
        // releases it at its end, so nothing else needs to happen here.
        try? await session.deactivate()
        return failure
    }

    /// Asks for the microphone, then for speech recognition.
    /// Returns the failure of the first permission that the user did not give, or nil.
    private func missingPermission() async -> TurnFailure? {
        guard await microphone.request() else {
            return .microphoneDenied
        }
        // The user may have cancelled the turn while iOS asked. Then do not ask again.
        guard !Task.isCancelled else {
            return nil
        }
        guard await speech.request() else {
            return .speechDenied
        }
        return nil
    }

    /// Plays the start cue, listens, and sends the question to the gateway.
    /// Returns why the turn failed, or nil.
    ///
    /// A cue is only a hint, so a cue that fails does not stop the turn. A broken audio engine
    /// also makes the transcriber fail, and that failure is spoken (ADR 0020).
    private func listenAndSend() async -> TurnFailure? {
        // The user may have cancelled the turn while the session started. Then no cue plays.
        guard !Task.isCancelled else {
            return nil
        }
        try? await cues.play(.start)
        guard !Task.isCancelled else {
            return nil
        }
        let locale = currentLocale()
        // An outcome that arrives after a cancel is dropped too.
        guard let outcome = await listen(locale: locale), !Task.isCancelled else {
            return nil
        }
        switch outcome {
        case .nothingHeard:
            try? await cues.play(.end)
            return nil
        case let .failed(failure):
            await speak(failure.spokenSentence)
            return failure
        case let .question(text):
            try? await cues.play(.confirm)
            guard !Task.isCancelled else {
                return nil
            }
            state = .thinking
            await receiveAnswer(to: TurnRequest(sessionID: sessionID, text: text, locale: locale))
            return nil
        }
    }

    /// Sends the question and waits until the answer stream ends or throws. Then the turn ends.
    private func receiveAnswer(to request: TurnRequest) async {
        let events = gateway.startTurn(request)
        // Task 6 replaces this loop: it handles the events and speaks the answer.
        do {
            for try await _ in events {}
        } catch {}
    }

    /// Speaks one sentence and returns when it has been spoken.
    private func speak(_ sentence: String) async {
        speaker.enqueue(sentence)
        await speaker.waitUntilFinished()
    }

    // MARK: Listening

    /// How the listening phase ended.
    private enum ListeningOutcome {
        /// The question, without white space at the start and the end. It is never empty.
        case question(String)
        /// No words came, or only white space.
        case nothingHeard
        case failed(TurnFailure)
    }

    /// Runs the transcriber and the three timers until the question is final (ADR 0020).
    ///
    /// The transcript updates and the fired timers arrive in one stream, and this loop reads them
    /// one at a time. So a timer and a text update never change the state at the same moment.
    /// When listening ends, for any reason, the transcriber is cancelled and every timer stops.
    /// Returns nil when the turn task is cancelled.
    private func listen(locale: String) async -> ListeningOutcome? {
        let (inputs, continuation) = AsyncStream.makeStream(of: ListeningInput.self)
        var timers = ListeningTimers(clock: clock, inputs: continuation)
        let updates = transcriber.transcribe(locale: locale)
        let forwarder = Task {
            do {
                for try await update in updates {
                    continuation.yield(.transcript(update))
                }
                continuation.yield(.transcriberFinished)
            } catch {
                continuation.yield(.transcriberFailed(String(describing: error)))
            }
        }
        defer {
            forwarder.cancel()
            timers.stopAll()
            continuation.finish()
            transcriber.cancel()
        }

        timers.start(.noSpeech, after: limits.noSpeech)
        var heardWords = false
        // The stream ends only when the task is cancelled, because `continuation.finish()` runs in `defer`.
        for await input in inputs {
            switch input {
            case let .transcript(.partial(text)):
                guard text != transcript else {
                    continue
                }
                transcript = text
                timers.start(.silence, after: limits.silence)
                if !heardWords, !Self.isBlank(text) {
                    heardWords = true
                    timers.stop(.noSpeech)
                    timers.start(.longestSentence, after: limits.longestSentence)
                }
            case let .transcript(.final(text)):
                transcript = text
                return endOfSpeech()
            case .transcriberFinished:
                // The recogniser stopped without a final text. The text so far is the question.
                return endOfSpeech()
            case let .transcriberFailed(description):
                return .failed(.transcriber(description))
            case let .timerFired(timer, id):
                guard timers.isRunning(timer, id: id) else {
                    // The timer was restarted or stopped after it fired.
                    continue
                }
                // Silence and the longest sentence make the text final. With no speech, it is empty.
                return endOfSpeech()
            }
        }
        return nil
    }

    /// Makes the transcript the question, and records the end of speech.
    private func endOfSpeech() -> ListeningOutcome {
        let question = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else {
            // The gateway rejects an empty text, so it is not sent.
            return .nothingHeard
        }
        timings?.endOfSpeech = clock.now() - turnStart
        return .question(question)
    }

    private static func isBlank(_ text: String) -> Bool {
        text.allSatisfy(\.isWhitespace)
    }
}

/// One thing that happened while listening.
private enum ListeningInput: Sendable {
    case transcript(TranscriptUpdate)
    /// The transcriber's stream ended without a final text.
    case transcriberFinished
    /// The transcriber's stream threw. The text is the error, for logs.
    case transcriberFailed(String)
    /// A timer fired. `id` tells which start of the timer it was.
    case timerFired(ListeningTimer, id: Int)
}

private enum ListeningTimer: Sendable, Hashable {
    /// Restarts with every change of the text.
    case silence
    /// Starts at the first words.
    case longestSentence
    /// Runs from the start of listening until the first words.
    case noSpeech
}

/// The running timers of the listening phase. A timer sleeps on the clock, then sends
/// `.timerFired` with the number of its start. A restart gives the timer a new number,
/// so the listening loop can ignore a timer that fired just before it was restarted or stopped.
@MainActor
private struct ListeningTimers {
    private let clock: any TurnClock
    private let inputs: AsyncStream<ListeningInput>.Continuation
    private var running: [ListeningTimer: (id: Int, task: Task<Void, Never>)] = [:]
    private var lastID = 0

    init(clock: any TurnClock, inputs: AsyncStream<ListeningInput>.Continuation) {
        self.clock = clock
        self.inputs = inputs
    }

    /// Starts the timer, or starts it again from zero.
    mutating func start(_ timer: ListeningTimer, after duration: Duration) {
        running[timer]?.task.cancel()
        lastID += 1
        let id = lastID
        let task = Task { [clock, inputs] in
            do {
                try await clock.sleep(for: duration)
            } catch {
                // The clock throws only when the timer was stopped or restarted.
                return
            }
            inputs.yield(.timerFired(timer, id: id))
        }
        running[timer] = (id, task)
    }

    mutating func stop(_ timer: ListeningTimer) {
        running.removeValue(forKey: timer)?.task.cancel()
    }

    mutating func stopAll() {
        for (_, timer) in running {
            timer.task.cancel()
        }
        running = [:]
    }

    /// True when the timer runs and `id` is the number of its last start.
    func isRunning(_ timer: ListeningTimer, id: Int) -> Bool {
        running[timer]?.id == id
    }
}
