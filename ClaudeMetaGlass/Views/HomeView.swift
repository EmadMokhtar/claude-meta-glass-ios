import CMGCore
import SwiftUI
import UIKit

/// The Home screen.
///
/// Milestone 0 shows the app name and the turn state.
/// Milestone 2 adds the audio route line and the audio test.
/// Milestone 3 adds the gateway line, the talk button, the live transcript, the answer
/// and the time values of the last answer. The audio check stays below them.
struct HomeView: View {
    let composition: AppComposition

    @State private var gatewayStatus = GatewayStatus.checking
    /// Counts the reasons to check the gateway again. `.task(id:)` runs the check when it changes.
    @State private var gatewayCheckCount = 0
    @State private var showsSettings = false

    private var audio: AudioCheck {
        composition.audioCheck
    }

    private var coordinator: TurnCoordinator {
        composition.coordinator
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header
                gatewayLine
                TalkSection(coordinator: coordinator, audio: audio)
                audioCheck
            }
            .padding()
        }
        // Three tasks, because each of the first two waits for events until the screen goes away.
        .task {
            await audio.observeSession()
        }
        .task {
            await coordinator.observeAudioSession()
        }
        .task(id: gatewayCheckCount) {
            await checkGateway()
        }
        // A screen lock during a turn would break it: the app has no background audio in Milestone 3.
        // So the screen stays on while a turn runs, and may lock again in idle (ADR 0031).
        .onChange(of: coordinator.isBusy, initial: true) { _, isBusy in
            UIApplication.shared.isIdleTimerDisabled = isBusy
        }
        .sheet(isPresented: $showsSettings, onDismiss: { gatewayCheckCount += 1 }) {
            SettingsView(settings: composition.settings, tokens: composition.tokens)
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: "eyeglasses")
                .font(.system(size: 56))
                .accessibilityHidden(true)
            Text("Claude Meta Glass")
                .font(.title.bold())
            Text("State: \(coordinator.state.rawValue)")
                .font(.body.monospaced())
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) {
            Button {
                showsSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.title2)
            }
            .accessibilityLabel("Settings")
        }
    }

    private var gatewayLine: some View {
        Label {
            Text("Gateway: \(gatewayStatus.label)")
                .font(.headline)
        } icon: {
            Image(systemName: gatewayStatus.icon)
                .foregroundStyle(gatewayStatus.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var audioCheck: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Audio check")
                .font(.title3.bold())
            AudioCheckSection(audio: audio)
                // The audio check and a voice turn cannot share the microphone (ruling R28).
                .disabled(coordinator.isBusy)
        }
    }

    /// Asks the gateway if it is up. Runs when the screen appears and after Settings closes.
    private func checkGateway() async {
        // `checkHealth()` also returns false for a missing setup, so "not set up" is told apart here.
        guard gatewayConfiguration(settings: composition.settings, tokens: composition.tokens) != nil else {
            gatewayStatus = .notSetUp
            return
        }
        gatewayStatus = .checking
        let isReachable = await composition.gateway.checkHealth()
        // A newer check has replaced this one, and the request was cancelled. Its false answer is not true.
        guard !Task.isCancelled else {
            return
        }
        gatewayStatus = isReachable ? .reachable : .notReachable
    }
}

/// What the gateway line says.
private enum GatewayStatus {
    case checking
    case reachable
    case notReachable
    /// No token, or no address that can work.
    case notSetUp

    var label: String {
        switch self {
        case .checking: "checking…"
        case .reachable: "reachable"
        case .notReachable: "not reachable"
        case .notSetUp: "not set up"
        }
    }

    var icon: String {
        switch self {
        case .checking: "ellipsis.circle"
        case .reachable: "checkmark.circle.fill"
        case .notReachable: "xmark.circle.fill"
        case .notSetUp: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .checking: .secondary
        case .reachable: .green
        case .notReachable: .red
        case .notSetUp: .orange
        }
    }
}

#Preview {
    HomeView(composition: AppComposition())
}
