import CMGCore
import SwiftUI

/// The Home screen.
///
/// Milestone 0 shows the app name and the turn state.
/// Milestone 2 adds the audio route line and the audio test.
/// Milestone 3 adds the talk button, the live transcript, the answer
/// and the four time values of the last turn.
struct HomeView: View {
    let audio: AudioCheck
    private let state: TurnState = .idle

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    Image(systemName: "eyeglasses")
                        .font(.system(size: 56))
                        .accessibilityHidden(true)
                    Text("Claude Meta Glass")
                        .font(.title.bold())
                    Text("State: \(state.rawValue)")
                        .font(.body.monospaced())
                        .foregroundStyle(.secondary)
                }
                AudioCheckSection(audio: audio)
            }
            .padding()
        }
        .task {
            await audio.observeSession()
        }
    }
}

#Preview {
    HomeView(audio: ClaudeMetaGlassApp.makeAudioCheck())
}
