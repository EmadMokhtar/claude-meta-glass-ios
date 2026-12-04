// The voice parts of the app, as protocols. `CMGSpeech` and `CMGGateway` have the real
// versions. Tests replace them with fakes. See "Speech to text" and "Text to speech" in docs/PLAN.md.

/// What the speech recogniser hears.
public enum TranscriptUpdate: Sendable, Equatable {
    /// The text so far. It can still change.
    case partial(String)
    /// The text of the whole question. It does not change.
    case final(String)
}

/// Turns the user's speech into text.
@MainActor
public protocol Transcriber: AnyObject {
    /// Starts to listen and sends the text while the user speaks.
    /// The stream throws when recognition fails.
    func transcribe(locale: String) -> AsyncThrowingStream<TranscriptUpdate, any Error>

    /// Stops listening and drops the text.
    func cancel()
}

/// Speaks the answer, one sentence at a time.
@MainActor
public protocol Speaker: AnyObject {
    /// Called when the audio of a sentence starts to play. The first call marks the first sound.
    var onSentenceStarted: (@MainActor () -> Void)? { get set }

    /// Adds a sentence to the end of the queue.
    func enqueue(_ sentence: String)

    /// Returns when every queued sentence has been spoken, or when `stopNow()` was called.
    func waitUntilFinished() async

    /// Stops the current sentence and drops the queue.
    func stopNow()
}

/// Sends a question to the gateway and streams the answer.
public protocol GatewayClient: Sendable {
    /// Sends the request and streams the events of the answer.
    /// The stream throws a `GatewayError` when the gateway cannot be reached.
    ///
    /// The request is cancelled when the task that reads the stream is cancelled, or when the stream is released.
    /// A `break` out of the loop while the caller still holds the stream does not cancel it.
    func startTurn(_ request: TurnRequest) -> AsyncThrowingStream<TurnEvent, any Error>

    /// Asks the gateway if it is up. Returns true when it answers.
    func checkHealth() async -> Bool
}

/// The speech recognition permission of iOS.
public protocol SpeechPermission: Sendable {
    /// Asks the user the first time. Later calls return the stored answer.
    /// Returns true when the app may use speech recognition.
    func request() async -> Bool
}

/// The clock of a turn. Tests replace it, so they do not wait for real time.
public protocol TurnClock: Sendable {
    /// The time since the clock was created.
    func now() -> Duration

    /// Waits for `duration`. Throws `CancellationError` when the task is cancelled.
    func sleep(for duration: Duration) async throws
}

/// The real clock. It uses `ContinuousClock`, which also counts the time the device sleeps.
public struct SystemTurnClock: TurnClock {
    private let clock = ContinuousClock()
    private let start: ContinuousClock.Instant

    public init() {
        start = clock.now
    }

    public func now() -> Duration {
        start.duration(to: clock.now)
    }

    public func sleep(for duration: Duration) async throws {
        try await Task.sleep(for: duration)
    }
}
