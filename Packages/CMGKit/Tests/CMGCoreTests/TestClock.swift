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
        var wakeTimes: [Duration] = []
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

    /// The time of the clock at each wake-up by `advance(by:)`, in the order of the wake-ups.
    var wakeTimes: [Duration] {
        state.withLock { $0.wakeTimes }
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

    /// Moves the time forward and wakes every sleeper whose deadline has come, in the order of the deadlines,
    /// as a real clock does. Before it wakes a sleeper, the time moves to that sleeper's deadline.
    /// Sleepers with the same deadline wake in the order they started to sleep.
    /// At the end, the time is the old time plus `duration`.
    func advance(by duration: Duration) {
        let end = state.withLock { $0.now + duration }
        while let sleeper = state.withLock({ Self.removeFirstDue(until: end, from: &$0) }) {
            // Resumed outside the lock, so a woken task can use the clock at once.
            sleeper.continuation.resume()
        }
        state.withLock { $0.now = end }
    }

    /// Removes the sleeper with the earliest deadline that is not after `end`, and moves the time to its deadline.
    /// Returns nil when no deadline comes before `end`.
    private static func removeFirstDue(until end: Duration, from state: inout State) -> Sleeper? {
        // `min(by:)` keeps the first of equal deadlines, so equal deadlines wake in the order they started.
        guard let index = state.sleepers.indices.min(by: { state.sleepers[$0].deadline < state.sleepers[$1].deadline }),
              state.sleepers[index].deadline <= end else {
            return nil
        }
        let sleeper = state.sleepers.remove(at: index)
        state.now = max(state.now, sleeper.deadline)
        state.wakeTimes.append(state.now)
        return sleeper
    }
}
