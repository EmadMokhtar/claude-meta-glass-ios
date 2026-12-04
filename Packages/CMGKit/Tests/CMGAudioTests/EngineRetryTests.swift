@testable import CMGAudio
import Testing

/// Counts how often a step ran, and fails it with the given errors in order.
@MainActor
private final class Step {
    private var errors: [any Error]
    private(set) var runs = 0

    init(failingWith errors: [any Error]) {
        self.errors = errors
    }

    func run() throws -> String {
        runs += 1
        if !errors.isEmpty {
            throw errors.removeFirst()
        }
        return "done"
    }
}

@MainActor
struct EngineRetryTests {
    @Test func stepThatWorksRunsOnce() async throws {
        let step = Step(failingWith: [])

        let result = try await retryingOnceIfEngineStopped { try step.run() }

        #expect(result == "done")
        #expect(step.runs == 1)
    }

    @Test func stepRunsAgainAfterTheEngineStopped() async throws {
        let step = Step(failingWith: [AudioEngineError.engineStopped])

        let result = try await retryingOnceIfEngineStopped { try step.run() }

        #expect(result == "done")
        #expect(step.runs == 2)
    }

    @Test func secondEngineStopIsReported() async {
        let step = Step(failingWith: [AudioEngineError.engineStopped, AudioEngineError.engineStopped])

        await #expect(throws: AudioEngineError.engineStopped) {
            try await retryingOnceIfEngineStopped { try step.run() }
        }
        #expect(step.runs == 2)
    }

    @Test func otherErrorsAreNotRetried() async {
        let step = Step(failingWith: [AudioEngineError.noInput])

        await #expect(throws: AudioEngineError.noInput) {
            try await retryingOnceIfEngineStopped { try step.run() }
        }
        #expect(step.runs == 1)
    }

    /// A cancelled test must stop, not start the step again.
    @Test func cancelledTaskIsNotRetried() async {
        let step = Step(failingWith: [AudioEngineError.engineStopped])

        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await retryingOnceIfEngineStopped { try step.run() }
        }

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
        #expect(step.runs == 1)
    }
}
