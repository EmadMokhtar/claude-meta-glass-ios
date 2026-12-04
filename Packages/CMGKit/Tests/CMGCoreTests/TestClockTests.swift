import Testing

/// Tests of `TestClock` itself, because every timer test depends on it.
// The time limit turns a test that waits forever into a failure.
@Suite(.timeLimit(.minutes(1)))
@MainActor
struct TestClockTests {
    @Test func advanceWakesSleepersInTheOrderOfTheirDeadlines() async throws {
        let clock = TestClock()
        let late = Task {
            try await clock.sleep(for: .seconds(2))
            return clock.now()
        }
        await waitUntil { clock.sleeperCount == 1 }
        // It starts to sleep second, but its deadline comes first.
        let early = Task {
            try await clock.sleep(for: .seconds(1))
            return clock.now()
        }
        await waitUntil { clock.sleeperCount == 2 }

        clock.advance(by: .seconds(3))

        // The clock started at 100 s.
        #expect(clock.wokenDeadlines == [.seconds(101), .seconds(102)])
        // Woken code sees the final time, not its deadline.
        #expect(try await early.value == .seconds(103))
        #expect(try await late.value == .seconds(103))
    }
}
