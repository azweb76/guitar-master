import SwiftUI

/// Per-guitar listening calibration: a quiet-room level check sets the sensitivity gate, and a
/// click round trip sets the latency offset used when grading timing.
struct CalibrationView: View {
    @Binding var guitar: Guitar
    @StateObject private var model = CalibrationModel()

    var body: some View {
        Form {
            Section {
                LevelMeter(db: model.levelDB, gateDB: 20 * log10(guitar.sensitivityGate))
                Button(model.measuringRoom ? "Listening to the room…" : "Measure the room (stay quiet, 3 s)") {
                    Task { if let gate = await model.measureRoom() { guitar.sensitivityGate = gate } }
                }
                .disabled(model.busy)
            } header: { Text("Sensitivity") } footer: {
                Text("Sets the line below which sound counts as silence: a little above your room's background noise.")
            }

            Section {
                Button(model.measuringLatency ? "Playing clicks…" : "Measure latency (5 clicks)") {
                    Task { if let offset = await model.measureLatency() { guitar.latencyOffset = offset } }
                }
                .disabled(model.busy || AudioInput.isSimulated)
                if !model.roundTrips.isEmpty {
                    Text(model.roundTrips.map { String(format: "%.0f", $0 * 1000) }.joined(separator: ", ") + " ms").font(.footnote.monospacedDigit())
                }
            } header: { Text("Timing") } footer: {
                Text("Keep the phone where it sits when you practice, speaker unobstructed. Plays five clicks and times how late they're heard.")
            }
            if let error = model.error { Text(error).foregroundStyle(DesignTokens.wrong) }
        }
        .navigationTitle("Calibrate")
        .task { await model.start(gate: guitar.sensitivityGate) }
        .onDisappear { model.stop() }
    }
}

@MainActor
final class CalibrationModel: ObservableObject {
    @Published private(set) var levelDB: Double = -80
    @Published private(set) var measuringRoom = false
    @Published private(set) var measuringLatency = false
    @Published private(set) var roundTrips: [Double] = []
    @Published private(set) var error: String?
    var busy: Bool { measuringRoom || measuringLatency }

    private let input = AudioInput()
    nonisolated(unsafe) private var engine: ListeningEngine?
    nonisolated(unsafe) private var rmsLog: [Float] = []
    nonisolated(unsafe) private var onsets: [Double] = []
    nonisolated(unsafe) private var lastPush = 0.0

    func start(gate: Double) async {
        do {
            try await input.start { [weak self] samples, rate in
                guard let self else { return }
                if self.engine == nil {
                    var s = ListeningEngine.Settings(); s.gate = Float(gate)
                    let e = ListeningEngine(sampleRate: rate, settings: s)
                    e.onFrame = { [weak self] f in self?.frame(f) }
                    self.engine = e
                }
                self.engine?.feed(samples)
            }
        } catch { self.error = error.localizedDescription }
    }

    func stop() { input.stop() }

    nonisolated private func frame(_ f: ListeningFrame) {
        rmsLog.append(f.rms)
        if f.onset, let t = f.onsetTime { onsets.append(t) }
        guard f.time - lastPush > 1.0 / 20 else { return }
        lastPush = f.time
        let db = 20 * log10(max(Double(f.rms), 1e-6))
        Task { @MainActor in self.levelDB = db }
    }

    /// Gate = 2.5 × the room's 90th-percentile RMS, never below −60 dB.
    func measureRoom() async -> Double? {
        measuringRoom = true
        defer { measuringRoom = false }
        input.queue.sync { rmsLog = [] }
        try? await Task.sleep(for: .seconds(3))
        let log = input.queue.sync { rmsLog }.sorted()
        guard !log.isEmpty else { return nil }
        let p90 = Double(log[Int(Double(log.count - 1) * 0.9)])
        return max(0.001, min(0.05, p90 * 2.5))
    }

    /// Residual latency: when the click's onset is heard vs. when we predicted it would arrive.
    func measureLatency() async -> Double? {
        measuringLatency = true
        defer { measuringLatency = false }
        roundTrips = []
        // The click must not be blanked here: we want to hear it.
        input.queue.sync { engine?.settings.gate = 0.001 }
        for _ in 0..<5 {
            input.queue.sync { onsets = [] }
            let predicted = input.playClick()
            try? await Task.sleep(for: .milliseconds(600))
            let heard = input.queue.sync { onsets }.first { $0 >= predicted - 0.05 && $0 < predicted + 0.4 }
            if let heard { roundTrips.append(heard - predicted) }
        }
        guard roundTrips.count >= 3 else {
            error = "Couldn't hear the clicks. Turn the volume up and try again somewhere quiet."
            return nil
        }
        error = nil
        return roundTrips.sorted()[roundTrips.count / 2]
    }
}
