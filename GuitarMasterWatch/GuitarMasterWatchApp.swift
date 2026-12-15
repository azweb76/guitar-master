import SwiftUI

@main
struct GuitarMasterWatchApp: App {
    @StateObject private var metronome = WatchMetronome()

    var body: some Scene {
        WindowGroup {
            WatchMetronomeView().environmentObject(metronome)
        }
    }
}
