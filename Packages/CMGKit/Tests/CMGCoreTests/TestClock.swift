import CMGCore
import os

/// A clock for tests. Time moves only when the test calls `advance(by:)`, so a test of the
/// 6 s no-speech limit takes no real time.
///
/// It starts at 100 seconds, not at zero, so a time that is not measured from the trigger
/// is wrong by 100 seconds in a test.
///
/// The test and the tasks that sleep can run on different threads, so every access goes through the lock.
final class TestClock: TurnClock {
    private struct Sleeper {
        let id: Int
        let deadline: Duration
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now: Duration
        var lastID = 0
        var sleepers: [Sleeper] = []
        var wokenDeadlines: [Duration] = []
    }

    /// What `sleep(for:)` does after it looked at the clock.
    private enum SleepStart {
        case wait
        case wakeNow
        case cancelled
    }

    private let state: OSAllocatedUnfairLock<State>

    init(start: Duration = .seconds(100)) {
        state = OSAllocatedUnfairLock(initialState: State(now: start))
    }

    /// The number of tasks that wait in `sleep(for:)`.
    var sleeperCount: Int {
        state.withLock { $0.sleepers.count }
    }

    /// The deadline of each sleeper that `advance(by:)` woke, in the order of the wake-ups.
    /// A woken task does not run at once, so only this list shows the order of the wake-ups.
    var wokenDeadlines: [Duration] {
        state.withLock { $0.wokenDeadlines }
    }

    func now() -> Duration {
        state.withLock { $0.now }
    }

    /// Waits until `advance(by:)` moves the time to the deadline or past it.
    /// Throws `CancellationError` when the task is cancelled.
    func sleep(for duration: Duration) async throws {
        let id = state.withLock { state in
            state.lastID += 1
            return state.lastID
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let start: SleepStart = state.withLock { state in
                    // Checked under the lock: a cancel that comes later finds the sleeper in the list.
                    if Task.isCancelled {
                        return .cancelled
                    }
                    let deadline = state.now + duration
                    if deadline <= state.now {
                        return .wakeNow
                    }
                    state.sleepers.append(Sleeper(id: id, deadline: deadline, continuation: continuation))
                    return .wait
                }
                switch start {
                case .wait:
                    break
                case .wakeNow:
                    continuation.resume()
                case .cancelled:
                    continuation.resume(throwing: CancellationError())
                }
            }
        } onCancel: {
            let sleeper = state.withLock { state -> Sleeper? in
                guard let index = state.sleepers.firstIndex(where: { $0.id == id }) else {
                    return nil
                }
                return state.sleepers.remove(at: index)
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    /// Moves the time forward by `duration` and wakes every sleeper whose deadline has come.
    ///
    /// It promises only the order of the wake-ups: in the order of the deadlines, and sleepers with the same
    /// deadline in the order they started to sleep. The time moves to its end before the first wake-up, so a woken
    /// task sees the final time, not its deadline. A woken task on the main actor, as in the tests, runs only
    /// after this method has returned.
    func advance(by duration: Duration) {
        let due = state.withLock { state in
            state.now += duration
            let now = state.now
            // The ID of a sleeper grows with the start of its sleep, so it orders equal deadlines.
            let due = state.sleepers
                .filter { $0.deadline <= now }
                .sorted { ($0.deadline, $0.id) < ($1.deadline, $1.id) }
            state.sleepers.removeAll { $0.deadline <= now }
            state.wokenDeadlines += due.map(\.deadline)
            return due
        }
        // Resumed outside the lock, so a woken task can use the clock at once.
        for sleeper in due {
            sleeper.continuation.resume()
        }
    }
}
