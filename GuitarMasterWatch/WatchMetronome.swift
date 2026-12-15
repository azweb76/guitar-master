import Foundation
import WatchConnectivity
import WatchKit

/// A haptic metronome: a tap on the wrist for every beat, a stronger one on beat 1. Runs on its
/// own (tempo from the Digital Crown) or in step with the iPhone's metronome and lesson count-ins.
@MainActor
final class WatchMetronome: NSObject, ObservableObject {
    @Published var bpm: Double = 80
    @Published var beatsPerBar = 4
    @Published private(set) var isRunning = false
    @Published private(set) var beat = -1
    @Published private(set) var followsPhone = false

    private var clock: MetronomeClock?
    private var timer: Timer?

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func toggle() { isRunning ? stop() : start(at: Date().addingTimeInterval(0.1), fromPhone: false) }

    func start(at date: Date, fromPhone: Bool) {
        stop()
        clock = MetronomeClock(bpm: bpm, beatsPerBar: beatsPerBar, startAt: date.timeIntervalSince1970)
        followsPhone = fromPhone
        isRunning = true
        scheduleNext()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        clock = nil
        isRunning = false
        followsPhone = false
        beat = -1
    }

    /// One-shot timers re-aimed at each beat's wall-clock time, so the taps don't drift.
    private func scheduleNext() {
        guard let clock else { return }
        let next = clock.nextBeat(after: Date().timeIntervalSince1970 + 0.005)
        let delay = max(0, next.time - Date().timeIntervalSince1970)
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isRunning, let clock = self.clock else { return }
                self.beat = next.index
                WKInterfaceDevice.current().play(clock.isDownbeat(next.index) ? .start : .click)
                self.scheduleNext()
            }
        }
    }

    fileprivate func handle(_ message: [String: Any]) {
        guard let command = MetronomeCommand(message: message) else { return }
        switch command.action {
        case .start:
            bpm = command.bpm
            beatsPerBar = command.beatsPerBar
            start(at: Date(timeIntervalSince1970: command.startAt), fromPhone: true)
        case .stop:
            if followsPhone { stop() }
        }
    }
}

extension WatchMetronome: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {}

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let copy = message as [String: Any]
        let sendable = SendableMessage(value: copy)
        Task { @MainActor in self.handle(sendable.value) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let sendable = SendableMessage(value: context)
        Task { @MainActor in self.handle(sendable.value) }
    }
}

private struct SendableMessage: @unchecked Sendable { var value: [String: Any] }
