import CMGCore
import MediaPlayer

// CMGTriggers: one type per trigger source. See "Triggers" in docs/PLAN.md.
// Import rule: MediaPlayer is allowed only here. No Apple speech framework, and no Meta toolkit.

/// Trigger T3 of docs/PLAN.md: a tap on the glasses, when it arrives as a media button.
///
/// It reports the play/pause button, and also the single commands "play" and "pause". The coordinator starts a question only
/// for the button, because glasses can send the single commands with no tap (ADR 0041).
///
/// iOS sends media buttons only to the app that is "Now Playing". So `start()` also shows the app as playing.
/// That takes the button away from a music app, so the app starts this trigger only with armed mode (ADR 0041).
@MainActor
public final class RemoteCommandTrigger: TriggerSource {
    /// The name on the lock screen and in the Control Center.
    private static let title = "Claude Meta Glass"

    public let events: AsyncStream<TriggerKind>
    private let continuation: AsyncStream<TriggerKind>.Continuation
    private let controls: any MediaControls
    private var isWatching = false

    public convenience init() {
        self.init(controls: SystemMediaControls())
    }

    init(controls: any MediaControls) {
        (events, continuation) = AsyncStream.makeStream()
        self.controls = controls
    }

    public func start() {
        guard !isWatching else {
            return
        }
        isWatching = true
        controls.addHandlers { [continuation] kind in
            continuation.yield(kind)
        }
        controls.setNowPlaying(title: Self.title)
    }

    public func stop() {
        guard isWatching else {
            return
        }
        isWatching = false
        controls.removeHandlers()
        controls.setNowPlaying(title: nil)
    }
}

/// Apple's media controls, as the trigger needs them. Tests use a fake.
@MainActor
protocol MediaControls: AnyObject {
    /// Calls `onCommand` for every play, pause and play/pause command. iOS chooses the thread.
    func addHandlers(_ onCommand: @escaping @Sendable (TriggerKind) -> Void)
    func removeHandlers()
    /// Shows the app as the one that plays. Nil ends it.
    func setNowPlaying(title: String?)
}

/// The real controls: `MPRemoteCommandCenter` for the buttons and `MPNowPlayingInfoCenter` for the title.
@MainActor
final class SystemMediaControls: MediaControls {
    private var targets: [(command: MPRemoteCommand, target: Any)] = []

    func addHandlers(_ onCommand: @escaping @Sendable (TriggerKind) -> Void) {
        for (command, kind) in Self.commands(of: .shared()) {
            let target = command.addTarget(handler: Self.handler { onCommand(kind) })
            targets.append((command, target))
        }
    }

    /// The commands that the app watches. A headset sends one of the three for a tap. Which one depends on the headset
    /// and on what it believes is playing.
    static func commands(of center: MPRemoteCommandCenter) -> [(command: MPRemoteCommand, kind: TriggerKind)] {
        [
            (center.togglePlayPauseCommand, .mediaButton),
            (center.playCommand, .playCommand),
            (center.pauseCommand, .pauseCommand),
        ]
    }

    func removeHandlers() {
        for (command, target) in targets {
            command.removeTarget(target)
        }
        targets = []
    }

    func setNowPlaying(title: String?) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = title.map {
            // The rate says "playing now".
            [MPMediaItemPropertyTitle: $0, MPNowPlayingInfoPropertyPlaybackRate: 1.0]
        }
    }

    /// Made outside the main actor on purpose: iOS may call the handler on another thread.
    private nonisolated static func handler(
        calling onPress: @escaping @Sendable () -> Void
    ) -> (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus {
        { _ in
            onPress()
            return .success
        }
    }
}
