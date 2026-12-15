import SwiftUI

@main
struct GuitarMasterApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

/// Phase 0: the app is the listening spike. The tab bar (Today, Learn, Practice, Tuner, Progress) arrives in Phase 1.
struct RootView: View {
    var body: some View {
        ListeningSpikeView()
            .tint(DesignTokens.accent)
    }
}
