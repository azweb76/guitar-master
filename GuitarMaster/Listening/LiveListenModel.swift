import Combine
import Foundation

/// Plain listening for the Tuner, Free play and "Listen to my guitar": current note, cents,
/// frequency, recent notes and (optionally) chord names. Analysis runs on the input's queue.
@MainActor
final class LiveListenModel: ObservableObject {
    struct Heard: Identifiable, Equatable { let id = UUID(); var name: String; var midi: Int; var time: Double }

    @Published private(set) var isListening = false
    @Published private(set) var error: String?
    @Published private(set) var levelDB: Double = -80
    @Published private(set) var note: (midi: Int, cents: Double)?
    @Published private(set) var frequency: Double = 0
    @Published private(set) var recent: [Heard] = []
    @Published private(set) var chord: String?
    /// Every stable pitch frame (for "Listen to my guitar"), cleared by `resetFrequencies`.
    @Published private(set) var stableFrequencies: [(midi: Int, hz: Double)] = []

    let input = AudioInput()
    var guitar: Guitar
    var namesChords: Bool
    private var startedAt: Date?

    nonisolated(unsafe) private var engine: ListeningEngine?
    nonisolated(unsafe) private var strums = StrumCollector()
    nonisolated(unsafe) private var lastPush = 0.0
    nonisolated(unsafe) private var pendingFrequencies: [(Int, Double)] = []
    nonisolated(unsafe) private var analysisGuitar: Guitar

    init(guitar: Guitar, namesChords: Bool = false) {
        self.guitar = guitar
        self.namesChords = namesChords
        analysisGuitar = guitar
    }

    var noteName: String? { note.map { Pitch.name(midi: $0.midi) } }

    /// Practice seconds since `start` (for the daily goal).
    var listenedSeconds: Double { startedAt.map { Date().timeIntervalSince($0) } ?? 0 }

    func start() async {
        guard !isListening else { return }
        error = nil
        let g = guitar
        input.queue.sync { analysisGuitar = g; engine = nil; strums = StrumCollector() }
        do {
            try await input.start { [weak self] samples, rate in self?.process(samples, rate: rate) }
            isListening = true
            startedAt = Date()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func stop() {
        input.stop()
        isListening = false
        note = nil
        levelDB = -80
    }

    func resetFrequencies() { stableFrequencies = [] }

    // MARK: Analysis

    nonisolated private func process(_ samples: [Float], rate: Double) {
        if engine == nil {
            var settings = ListeningEngine.Settings()
            settings.gate = Float(analysisGuitar.sensitivityGate)
            settings.referenceHz = analysisGuitar.referenceHz
            let engine = ListeningEngine(sampleRate: rate, settings: settings)
            engine.onFrame = { [weak self] in self?.frame($0) }
            engine.onNote = { [weak self] in self?.note($0) }
            self.engine = engine
        }
        engine?.feed(samples)
    }

    nonisolated private func frame(_ frame: ListeningFrame) {
        guard let engine else { return }
        if let stable = frame.stableNote, let raw = frame.rawNote, raw.midi == stable, let p = frame.pitch {
            pendingFrequencies.append((stable, p.frequency))
        }
        if let strum = strums.update(frame, chromaPower: engine.lastChromaPower, binHz: engine.chromaBinHz) {
            let shape = ChromaMatcher.identify(strum.observation, tuning: analysisGuitar.tuning)?.shape.name
            Task { @MainActor in if self.namesChords { self.chord = shape ?? self.chord } }
        }
        guard frame.time - lastPush > 1.0 / 30 else { return }
        lastPush = frame.time
        let db = 20 * log10(max(Double(frame.rms), 1e-6))
        let current: (Int, Double)? = frame.stableNote.flatMap { s in frame.rawNote.flatMap { $0.midi == s ? (s, $0.cents) : nil } }
        let hz = frame.pitch?.frequency
        let freqs = pendingFrequencies
        pendingFrequencies = []
        Task { @MainActor in
            self.levelDB = db
            if let current {
                self.note = current
                if let hz { self.frequency = hz }
            } else if frame.stableNote == nil {
                self.note = nil
            }
            self.stableFrequencies += freqs.map { (midi: $0.0, hz: $0.1) }
        }
    }

    nonisolated private func note(_ event: NoteEvent) {
        let heard = Heard(name: Pitch.name(midi: event.midi), midi: event.midi, time: event.onsetTime)
        Task { @MainActor in
            self.recent.insert(heard, at: 0)
            if self.recent.count > 16 { self.recent.removeLast() }
        }
    }
}
