import CMGCore
import MediaPlayer

// CMGTriggers: one type per trigger source. See "Triggers" in docs/PLAN.md.
// Import rule: MediaPlayer is allowed only here. No Apple speech framework, and no Meta toolkit.

/// Trigger T3 of docs/PLAN.md: a tap on the glasses, when it arrives as a media button (play or pause).
///
/// iOS sends media buttons only to the app that is "Now Playing". So `start()` also shows the app as playing.
/// That takes the button away from a music app, so the app starts this trigger only with armed mode (ADR 0038).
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
        controls.addHandlers { [continuation] in
            continuation.yield(.mediaButton)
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
    /// Calls `onPress` for every press of play, pause or the play/pause button. iOS chooses the thread.
    func addHandlers(_ onPress: @escaping @Sendable () -> Void)
    func removeHandlers()
    /// Shows the app as the one that plays. Nil ends it.
    func setNowPlaying(title: String?)
}

/// The real controls: `MPRemoteCommandCenter` for the buttons and `MPNowPlayingInfoCenter` for the title.
@MainActor
final class SystemMediaControls: MediaControls {
    private var targets: [(command: MPRemoteCommand, target: Any)] = []

    func addHandlers(_ onPress: @escaping @Sendable () -> Void) {
        let center = MPRemoteCommandCenter.shared()
        // A headset sends one of the three for a press. Which one depends on the headset and on what it believes is playing.
        for command in [center.togglePlayPauseCommand, center.playCommand, center.pauseCommand] {
            let target = command.addTarget(handler: Self.handler(calling: onPress))
            targets.append((command, target))
        }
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
