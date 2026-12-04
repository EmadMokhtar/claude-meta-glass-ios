import CMGCore
import Testing

struct TurnStateTests {
    @Test func statesMatchThePlan() {
        #expect(TurnState.allCases == [.idle, .listening, .thinking, .capturing, .speaking])
    }

    @Test func rawValuesAreTheStateNames() {
        #expect(TurnState.idle.rawValue == "idle")
        #expect(TurnState(rawValue: "speaking") == .speaking)
    }
}
