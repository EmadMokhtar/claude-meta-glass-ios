import CMGCore
@testable import CMGTriggers
import Testing

/// Stands in for Apple's media controls.
@MainActor
private final class FakeMediaControls: MediaControls {
    private(set) var addCount = 0
    private(set) var removeCount = 0
    private(set) var title: String?
    private var onPress: (@Sendable () -> Void)?

    func addHandlers(_ onPress: @escaping @Sendable () -> Void) {
        addCount += 1
        self.onPress = onPress
    }

    func removeHandlers() {
        removeCount += 1
        onPress = nil
    }

    func setNowPlaying(title: String?) {
        self.title = title
    }

    /// The user presses a media button, for example with a tap on the glasses.
    func press() {
        onPress?()
    }
}

/// Tests of the media button trigger (T3 in docs/PLAN.md). If a tap on the glasses gives a media button at all,
/// only the glasses can show.
// The time limit turns a test that waits forever into a failure.
@Suite(.timeLimit(.minutes(1)))
@MainActor
struct RemoteCommandTriggerTests {
    private let controls = FakeMediaControls()
    private let trigger: RemoteCommandTrigger

    init() {
        trigger = RemoteCommandTrigger(controls: controls)
    }

    @Test func everyPressGivesOneEvent() async {
        trigger.start()

        controls.press()
        controls.press()

        var events = trigger.events.makeAsyncIterator()
        #expect(await events.next() == .mediaButton)
        #expect(await events.next() == .mediaButton)
    }

    @Test func startingShowsTheAppAsNowPlaying() {
        #expect(controls.title == nil)

        trigger.start()

        #expect(controls.title == "Claude Meta Glass")
    }

    @Test func startingTwiceAddsTheHandlersOnce() {
        trigger.start()
        trigger.start()

        #expect(controls.addCount == 1)
    }

    @Test func stoppingRemovesTheHandlersAndTheTitle() {
        trigger.start()

        trigger.stop()
        trigger.stop()

        #expect(controls.removeCount == 1)
        #expect(controls.title == nil)
    }

    @Test func aLaterStartWorksAgain() async {
        trigger.start()
        trigger.stop()

        trigger.start()
        controls.press()

        #expect(controls.addCount == 2)
        #expect(controls.title == "Claude Meta Glass")
        var events = trigger.events.makeAsyncIterator()
        #expect(await events.next() == .mediaButton)
    }
}
