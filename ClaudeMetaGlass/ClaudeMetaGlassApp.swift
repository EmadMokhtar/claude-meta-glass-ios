import CMGAudio
import CMGCore
import CMGGateway
import CMGSpeech
import SwiftUI

/// Entry point of the app. It creates the real parts and hands them to the views.
///
/// Milestone 5 adds the toolkit set-up here: `Wearables.configure()` at start
/// and the URL callback in `.onOpenURL`.
@main
struct ClaudeMetaGlassApp: App {
    @State private var composition = AppComposition()

    var body: some Scene {
        WindowGroup {
            HomeView(composition: composition)
        }
    }
}

/// The real parts of the app, built once. The App creates one in its `@State`, so no view body builds them again.
///
/// There is one audio session manager, one audio engine, one settings store and one Keychain token store.
/// The audio check, the turn coordinator and the transcriber share the engine, so the cues, the recording
/// and the speech recogniser all use the same audio route (ADR 0024).
@MainActor
final class AppComposition {
    let settings: SettingsStore
    let tokens: any TokenStore
    let gateway: any GatewayClient
    let audioCheck: AudioCheck
    let coordinator: TurnCoordinator

    init() {
        let settings = SettingsStore(defaults: .standard)
        let tokens = KeychainTokenStore()
        let session = AudioSessionManager()
        // One engine plays the cues and records, and its input tap feeds the speech recogniser.
        let engine = AudioEngineController()
        // The client asks for the address and the token on every request, so a change in Settings applies at once (ADR 0019).
        let gateway = HTTPGatewayClient(configuration: { gatewayConfiguration(settings: settings, tokens: tokens) })
        let microphone = SystemMicrophonePermission()
        // The audio check and voice cannot use the audio together, whatever starts them (ADR 0033).
        let ownership = AudioOwnership()

        let clock = SystemTurnClock()
        let voice = VoiceSession(session: session, engine: engine, microphone: microphone, ownership: ownership, clock: clock)

        self.settings = settings
        self.tokens = tokens
        self.gateway = gateway
        audioCheck = AudioCheck(session: session, loopback: engine, cues: engine, permission: microphone, ownership: ownership)
        coordinator = TurnCoordinator(
            voice: voice,
            cues: engine,
            microphone: microphone,
            speech: SpeechRecognitionPermission(),
            transcriber: SystemTranscriber(engine: engine),
            speaker: SystemSpeaker(locale: { settings.localeIdentifier }),
            gateway: gateway,
            clock: clock,
            locale: { settings.localeIdentifier }
        )
    }
}
