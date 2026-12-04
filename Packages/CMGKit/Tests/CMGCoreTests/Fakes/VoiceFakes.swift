import CMGCore

// Fakes of the voice parts of a turn. They write to the same `CallLog` as the audio fakes,
// so a test can check the order of all steps of a turn.

@MainActor
final class FakeSpeechPermission: SpeechPermission {
    private let log: CallLog
    var granted = true

    init(log: CallLog) {
        self.log = log
    }

    func request() async -> Bool {
        log.append("speech-permission")
        return granted
    }
}

@MainActor
final class FakeTranscriber: Transcriber {
    private let log: CallLog
    private var continuation: AsyncThrowingStream<TranscriptUpdate, any Error>.Continuation?
    /// True from `transcribe(locale:)` until `cancel()`.
    private(set) var isTranscribing = false

    init(log: CallLog) {
        self.log = log
    }

    func transcribe(locale: String) -> AsyncThrowingStream<TranscriptUpdate, any Error> {
        log.append("transcribe(\(locale))")
        let (stream, continuation) = AsyncThrowingStream<TranscriptUpdate, any Error>.makeStream()
        self.continuation = continuation
        isTranscribing = true
        return stream
    }

    func cancel() {
        log.append("transcriber.cancel")
        isTranscribing = false
        continuation?.finish()
        continuation = nil
    }

    /// Sends text, as if the user spoke. Does nothing after `cancel()`.
    func send(_ update: TranscriptUpdate) {
        continuation?.yield(update)
    }

    /// Ends the stream without a final text.
    func finish() {
        continuation?.finish()
    }

    /// Ends the stream with an error, as when recognition fails.
    func fail(_ error: any Error) {
        continuation?.finish(throwing: error)
    }
}

@MainActor
final class FakeSpeaker: Speaker {
    private let log: CallLog
    var onSentenceStarted: (@MainActor () -> Void)?
    /// When set, `waitUntilFinished()` waits at this gate after logging the call, like a long sentence.
    var finishGate: Gate?

    init(log: CallLog) {
        self.log = log
    }

    func enqueue(_ sentence: String) {
        log.append("speak(\(sentence))")
    }

    func waitUntilFinished() async {
        log.append("speaker.wait")
        if let finishGate {
            await finishGate.wait()
        }
    }

    func stopNow() {
        log.append("speaker.stop")
    }
}

/// `GatewayClient.startTurn(_:)` is not isolated to the main actor, so it cannot be a
/// main-actor method. The coordinator calls it on the main actor, and `assumeIsolated`
/// stops the test if that changes.
@MainActor
final class FakeGateway: GatewayClient {
    private let log: CallLog
    private(set) var requests: [TurnRequest] = []
    private var continuation: AsyncThrowingStream<TurnEvent, any Error>.Continuation?

    init(log: CallLog) {
        self.log = log
    }

    nonisolated func startTurn(_ request: TurnRequest) -> AsyncThrowingStream<TurnEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream<TurnEvent, any Error>.makeStream()
        MainActor.assumeIsolated {
            log.append("startTurn(\(request.text))")
            requests.append(request)
            self.continuation = continuation
        }
        return stream
    }

    func checkHealth() async -> Bool {
        true
    }

    /// Sends an event of the answer of the last request.
    func send(_ event: TurnEvent) {
        continuation?.yield(event)
    }

    /// Ends the answer stream of the last request, with an error when one is given.
    func finish(throwing error: (any Error)? = nil) {
        continuation?.finish(throwing: error)
        continuation = nil
    }
}

/// Lets the main-actor tasks of the code under test handle what the fakes sent.
/// Use it only before a check that something did NOT happen: there is nothing to wait for then.
/// The main actor runs its jobs in order, so a few hops are enough. 100 is far more than needed.
@MainActor
func settle() async {
    for _ in 0..<100 {
        await Task.yield()
    }
}
