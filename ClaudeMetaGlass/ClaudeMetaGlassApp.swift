import SwiftUI

/// Entry point of the app.
///
/// Milestone 5 adds the toolkit set-up here: `Wearables.configure()` at start
/// and the URL callback in `.onOpenURL`.
@main
struct ClaudeMetaGlassApp: App {
    var body: some Scene {
        WindowGroup {
            HomeView()
        }
    }
}
