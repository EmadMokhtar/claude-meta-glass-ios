import CMGCore
import os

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
    /// `stopNow()` opens it, because the real speaker returns from the wait when it is stopped.
    /// When nil, `waitUntilFinished()` returns at once.
    var finishGate: Gate?
    /// The queued sentences, in order.
    private(set) var sentences: [String] = []
    /// When true, the audio of a sentence starts as soon as it is queued. When false, the test starts
    /// the audio with `startSentence()`, as when the real voice needs a moment.
    var startsSentencesAtOnce = true

    init(log: CallLog) {
        self.log = log
    }

    /// Queues the sentence, and starts its audio when `startsSentencesAtOnce` is true.
    func enqueue(_ sentence: String) {
        log.append("speak(\(sentence))")
        sentences.append(sentence)
        if startsSentencesAtOnce {
            onSentenceStarted?()
        }
    }

    /// Starts the audio of a queued sentence: calls `onSentenceStarted`.
    func startSentence() {
        onSentenceStarted?()
    }

    func waitUntilFinished() async {
        log.append("speaker.wait")
        if let finishGate {
            await finishGate.wait()
        }
    }

    func stopNow() {
        log.append("speaker.stop")
        finishGate?.open()
    }
}

/// Remembers that the consumer cancelled an answer stream. `onTermination` can run on any thread,
/// so the value sits behind a lock.
final class StreamCancelFlag: Sendable {
    private let value = OSAllocatedUnfairLock(initialState: false)

    var isSet: Bool {
        value.withLock { $0 }
    }

    func set() {
        value.withLock { $0 = true }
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
    private var lastCancelFlag: StreamCancelFlag?

    init(log: CallLog) {
        self.log = log
    }

    /// True when the consumer cancelled the answer stream of the last request: its task was cancelled,
    /// or it released the stream before the stream ended. This is how a real request is cancelled.
    var lastStreamWasCancelled: Bool {
        lastCancelFlag?.isSet ?? false
    }

    nonisolated func startTurn(_ request: TurnRequest) -> AsyncThrowingStream<TurnEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream<TurnEvent, any Error>.makeStream()
        let cancelFlag = StreamCancelFlag()
        continuation.onTermination = { termination in
            if case .cancelled = termination {
                cancelFlag.set()
            }
        }
        MainActor.assumeIsolated {
            log.append("startTurn(\(request.text))")
            requests.append(request)
            self.continuation = continuation
            lastCancelFlag = cancelFlag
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
