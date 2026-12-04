import CMGAudio
import CMGCore
import SwiftUI

/// Entry point of the app. It creates the real parts and hands them to the views.
///
/// Milestone 5 adds the toolkit set-up here: `Wearables.configure()` at start
/// and the URL callback in `.onOpenURL`.
@main
struct ClaudeMetaGlassApp: App {
    @State private var audioCheck = Self.makeAudioCheck()

    var body: some Scene {
        WindowGroup {
            HomeView(audio: audioCheck)
        }
    }

    /// One engine plays the cues and the recording, so both use the same audio route.
    static func makeAudioCheck() -> AudioCheck {
        let engine = AudioEngineController()
        return AudioCheck(
            session: AudioSessionManager(),
            loopback: engine,
            cues: engine,
            permission: SystemMicrophonePermission()
        )
    }
}
