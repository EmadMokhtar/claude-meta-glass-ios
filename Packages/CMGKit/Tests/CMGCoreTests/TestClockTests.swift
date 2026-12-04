import Testing

/// Tests of `TestClock` itself, because every timer test depends on it.
// The time limit turns a test that waits forever into a failure.
@Suite(.timeLimit(.minutes(1)))
@MainActor
struct TestClockTests {
    @Test func advanceWakesSleepersInTheOrderOfTheirDeadlines() async throws {
        let clock = TestClock()
        let late = Task { try await clock.sleep(for: .seconds(2)) }
        await waitUntil { clock.sleeperCount == 1 }
        // It starts to sleep second, but its deadline comes first.
        let early = Task { try await clock.sleep(for: .seconds(1)) }
        await waitUntil { clock.sleeperCount == 2 }

        clock.advance(by: .seconds(3))

        // The clock started at 100 s. It steps to each deadline before it wakes that sleeper.
        #expect(clock.wakeTimes == [.seconds(101), .seconds(102)])
        #expect(clock.now() == .seconds(103))
        try await early.value
        try await late.value
    }
}
