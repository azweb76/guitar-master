import Foundation
import WatchConnectivity

/// Sends the metronome to the Apple Watch app, which taps each beat on the wrist.
@MainActor
final class WatchLink: NSObject, ObservableObject {
    static let shared = WatchLink()

    @Published private(set) var isAvailable = false
    private static let enabledKey = "watchMetronome"
    var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.enabledKey); objectWillChange.send() }
    }

    private override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func startMetronome(bpm: Double, beatsPerBar: Int = 4, at date: Date) {
        send(.start(bpm: bpm, beatsPerBar: beatsPerBar, at: date))
    }

    func stopMetronome() { send(MetronomeCommand(action: .stop)) }

    private func send(_ command: MetronomeCommand) {
        guard isEnabled, WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        if session.isReachable {
            session.sendMessage(command.message, replyHandler: nil, errorHandler: nil)
        } else if command.action == .stop {
            try? session.updateApplicationContext(command.message)
        }
    }

    private func refresh() {
        let s = WCSession.default
        isAvailable = s.activationState == .activated && s.isPaired && s.isWatchAppInstalled
    }
}

extension WatchLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.refresh() }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.refresh() }
    }
}
