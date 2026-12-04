import CMGCore
import Testing

/// One ordered list of calls, shared by all audio fakes, so a test can check the order of steps.
@MainActor
final class CallLog {
    private(set) var entries: [String] = []

    func append(_ entry: String) {
        entries.append(entry)
    }
}

struct FakeAudioError: Error, Equatable {
    let message: String
}

@MainActor
final class FakeAudioSession: AudioSessionManaging {
    nonisolated let events: AsyncStream<AudioSessionEvent>
    private let continuation: AsyncStream<AudioSessionEvent>.Continuation
    private let log: CallLog

    var routeAfterActivation: AudioRoute
    var routeNow: AudioRoute = .none
    var activationError: FakeAudioError?

    init(log: CallLog, routeAfterActivation: AudioRoute) {
        (events, continuation) = AsyncStream.makeStream(of: AudioSessionEvent.self)
        self.log = log
        self.routeAfterActivation = routeAfterActivation
    }

    func send(_ event: AudioSessionEvent) {
        continuation.yield(event)
    }

    func currentRoute() async -> AudioRoute {
        routeNow
    }

    func activate(mode: AudioSessionMode) async throws -> AudioRoute {
        log.append("activate(\(mode.rawValue))")
        if let activationError {
            throw activationError
        }
        return routeAfterActivation
    }

    func deactivate() async {
        log.append("deactivate")
    }
}

@MainActor
final class FakeLoopback: AudioLoopback {
    private let log: CallLog
    /// When true, `record(for:)` waits until its task is cancelled, like a long recording.
    var recordWaitsUntilCancelled = false
    var recordError: FakeAudioError?

    init(log: CallLog) {
        self.log = log
    }

    func record(for duration: Duration) async throws {
        log.append("record(\(duration))")
        if let recordError {
            throw recordError
        }
        if recordWaitsUntilCancelled {
            try await Task.sleep(for: .seconds(3600))
        }
    }

    func playRecording() async throws {
        log.append("play")
    }

    func stop() {
        log.append("stop")
    }
}

@MainActor
final class FakeCues: CuePlaying {
    private let log: CallLog

    init(log: CallLog) {
        self.log = log
    }

    func play(_ cue: Cue) async throws {
        log.append("cue(\(cue.rawValue))")
    }
}

@MainActor
final class FakeMicrophonePermission: MicrophonePermission {
    private let log: CallLog
    var granted = true

    init(log: CallLog) {
        self.log = log
    }

    func request() async -> Bool {
        log.append("permission")
        return granted
    }
}

/// Waits until `condition` is true. Other main-actor tasks run between the checks.
/// Records a test issue when the condition stays false, instead of waiting forever.
@MainActor
func waitUntil(
    _ condition: () -> Bool,
    sourceLocation: SourceLocation = #_sourceLocation
) async {
    for _ in 0..<10_000 {
        if condition() {
            return
        }
        await Task.yield()
    }
    Issue.record("The condition did not become true.", sourceLocation: sourceLocation)
}
