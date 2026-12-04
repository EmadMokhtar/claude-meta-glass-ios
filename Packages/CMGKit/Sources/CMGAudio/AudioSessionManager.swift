import AVFAudio
import CMGCore
import os

/// The app's audio session: recording and playback through the glasses over Bluetooth HFP.
/// See "Audio session" in docs/PLAN.md.
///
/// The class holds no mutable state, so it is `Sendable`. Its async methods run off the
/// main actor, because `setActive` can block for a noticeable time.
public final class AudioSessionManager: AudioSessionManaging {
    private static let logger = Logger(subsystem: "ClaudeMetaGlass", category: "AudioSession")

    private let session: AVAudioSession

    public init() {
        session = .sharedInstance()
    }

    /// Each read returns a new stream with its own notification observers.
    /// The observers end when the reader stops reading.
    public var events: AsyncStream<AudioSessionEvent> {
        let session = session
        return AsyncStream { continuation in
            let routeChanges = Task {
                let notifications = NotificationCenter.default.notifications(
                    named: AVAudioSession.routeChangeNotification,
                    object: session
                )
                for await notification in notifications {
                    let reason = AudioRouteChangeReason(userInfo: notification.userInfo)
                    continuation.yield(.routeChanged(AudioRoute(session.currentRoute), reason: reason))
                }
            }
            let interruptions = Task {
                let notifications = NotificationCenter.default.notifications(
                    named: AVAudioSession.interruptionNotification,
                    object: session
                )
                for await notification in notifications {
                    if let event = AudioSessionEvent.interruption(userInfo: notification.userInfo) {
                        continuation.yield(event)
                    }
                }
            }
            continuation.onTermination = { _ in
                routeChanges.cancel()
                interruptions.cancel()
            }
        }
    }

    public func currentRoute() async -> AudioRoute {
        AudioRoute(session.currentRoute)
    }

    public func activate(mode: AudioSessionMode) async throws -> AudioRoute {
        // `.allowBluetoothHFP` is the current name. Before the iOS 26 SDK it was `.allowBluetooth`.
        try session.setCategory(.playAndRecord, mode: mode.appleMode, options: [.allowBluetoothHFP])
        try session.setActive(true)
        preferBluetoothHFPInput()
        return AudioRoute(session.currentRoute)
    }

    public func deactivate() async {
        do {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // The route on the Home screen still shows the real state, so the app goes on.
            Self.logger.error("Deactivating the audio session failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// Asks iOS to use the Bluetooth HFP microphone when the current input is another one,
    /// for example when a wired headset is also connected.
    private func preferBluetoothHFPInput() {
        guard !AudioRoute(session.currentRoute).hasBluetoothHFPInput else {
            return
        }
        let available = session.availableInputs ?? []
        guard
            let preferred = AudioRoute.preferredInput(among: available.map(AudioPort.init)),
            let port = available.first(where: { $0.uid == preferred.id })
        else {
            return
        }
        do {
            try session.setPreferredInput(port)
        } catch {
            // Not fatal: the session works with another microphone, and the Home screen shows which one.
            Self.logger.error("Preferring the Bluetooth HFP input failed: \(String(describing: error), privacy: .public)")
        }
    }
}
