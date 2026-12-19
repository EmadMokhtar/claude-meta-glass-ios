import CMGCore
import MediaPlayer
@testable import CMGTriggers
import Testing

/// Stands in for Apple's media controls.
@MainActor
private final class FakeMediaControls: MediaControls {
    private(set) var addCount = 0
    private(set) var removeCount = 0
    private(set) var title: String?
    private var onCommand: (@Sendable (TriggerKind) -> Void)?

    func addHandlers(_ onCommand: @escaping @Sendable (TriggerKind) -> Void) {
        addCount += 1
        self.onCommand = onCommand
    }

    func removeHandlers() {
        removeCount += 1
        onCommand = nil
    }

    func setNowPlaying(title: String?) {
        self.title = title
    }

    /// iOS sends a command, for example after a tap on the glasses.
    func send(_ kind: TriggerKind = .mediaButton) {
        onCommand?(kind)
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

        controls.send()
        controls.send()

        var events = trigger.events.makeAsyncIterator()
        #expect(await events.next() == .mediaButton)
        #expect(await events.next() == .mediaButton)
    }

    /// The coordinator decides which command counts as a press, so each one arrives as what it is (ADR 0041).
    @Test func everyCommandKeepsItsKind() async {
        trigger.start()

        controls.send(.playCommand)
        controls.send(.pauseCommand)

        var events = trigger.events.makeAsyncIterator()
        #expect(await events.next() == .playCommand)
        #expect(await events.next() == .pauseCommand)
    }

    @Test func theCommandsOfIOSHaveTheRightKinds() {
        let center = MPRemoteCommandCenter.shared()
        let kinds = Dictionary(uniqueKeysWithValues: SystemMediaControls.commands(of: center).map {
            (ObjectIdentifier($0.command), $0.kind)
        })

        #expect(kinds == [
            ObjectIdentifier(center.togglePlayPauseCommand): .mediaButton,
            ObjectIdentifier(center.playCommand): .playCommand,
            ObjectIdentifier(center.pauseCommand): .pauseCommand,
        ])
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
        controls.send()

        #expect(controls.addCount == 2)
        #expect(controls.title == "Claude Meta Glass")
        var events = trigger.events.makeAsyncIterator()
        #expect(await events.next() == .mediaButton)
    }
}
