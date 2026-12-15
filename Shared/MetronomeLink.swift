import Foundation

/// iPhone → Apple Watch metronome messages (WatchConnectivity dictionaries) and the beat clock
/// both sides share. The phone sends a wall-clock start time so the watch taps in step with the
/// phone's clicks.
struct MetronomeCommand: Equatable, Sendable {
    enum Action: String, Sendable { case start, stop }
    var action: Action
    var bpm: Double = 80
    var beatsPerBar: Int = 4
    /// Wall-clock time (seconds since 1970) of beat 0.
    var startAt: Double = 0

    var message: [String: Any] {
        ["metronome": action.rawValue, "bpm": bpm, "beatsPerBar": beatsPerBar, "startAt": startAt]
    }

    init(action: Action, bpm: Double = 80, beatsPerBar: Int = 4, startAt: Double = 0) {
        self.action = action
        self.bpm = bpm
        self.beatsPerBar = beatsPerBar
        self.startAt = startAt
    }

    init?(message: [String: Any]) {
        guard let raw = message["metronome"] as? String, let action = Action(rawValue: raw) else { return nil }
        self.action = action
        bpm = (message["bpm"] as? Double) ?? 80
        beatsPerBar = (message["beatsPerBar"] as? Int) ?? 4
        startAt = (message["startAt"] as? Double) ?? 0
    }

    static func start(bpm: Double, beatsPerBar: Int = 4, at date: Date) -> MetronomeCommand {
        MetronomeCommand(action: .start, bpm: bpm, beatsPerBar: beatsPerBar, startAt: date.timeIntervalSince1970)
    }
}

/// Beat times from a start time and tempo.
struct MetronomeClock: Equatable, Sendable {
    var bpm: Double
    var beatsPerBar: Int = 4
    var startAt: Double

    var interval: Double { 60 / bpm }

    /// The next beat at or after `time` (index, its time); never before beat 0.
    func nextBeat(after time: Double) -> (index: Int, time: Double) {
        let index = max(0, Int(((time - startAt) / interval).rounded(.up)))
        return (index, startAt + Double(index) * interval)
    }

    func isDownbeat(_ index: Int) -> Bool { index % max(1, beatsPerBar) == 0 }
}
