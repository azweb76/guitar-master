import AVFoundation
import Combine
import Foundation

/// Drives the Phase 0 listening spike: runs an `AudioSource` into the `ListeningEngine` on a
/// background queue and publishes what it hears, plus latency, metronome-bleed and fixture tools.
@MainActor
final class ListeningSpikeModel: ObservableObject {
    enum SourceKind: Hashable {
        case microphone, mock
        case fixture(URL)

        var title: String {
            switch self {
            case .microphone: "Mic"
            case .mock: "Mock"
            case .fixture(let url): url.deletingPathExtension().lastPathComponent
            }
        }
    }

    struct HeardNote: Identifiable {
        let id = UUID()
        var name: String
        var cents: Double
        var onsetTime: Double
        var delayMs: Double?
    }

    // Source
    @Published var sourceKind: SourceKind
    @Published private(set) var isListening = false
    @Published private(set) var error: String?
    @Published private(set) var inputDescription = ""
    @Published private(set) var routeWarning: String?

    // Live
    @Published private(set) var levelDB: Double = -80
    @Published private(set) var noteName: String?
    @Published private(set) var cents: Double = 0
    @Published private(set) var frequency: Double = 0
    @Published private(set) var clarity: Double = 0
    @Published private(set) var recentNotes: [HeardNote] = []
    @Published private(set) var onsetCount = 0

    // Chords
    @Published var expectedChord: ChordShape?
    @Published private(set) var heardChord: String?
    @Published private(set) var verdict: ChromaMatcher.Verdict?
    @Published private(set) var verdictDetail = ""

    // Timing
    @Published private(set) var feedbackDelayMs: Double?
    @Published private(set) var roundTripMs: [Double] = []
    @Published private(set) var isMeasuringLatency = false

    // Metronome bleed
    @Published private(set) var metronomeOn = false
    @Published var bpm: Double = 80
    @Published var blankClicks = true { didSet { analysisQueue.async { [blank = blankClicks] in self.blankingEnabled = blank } } }
    @Published private(set) var notesDuringMetronome = 0
    @Published private(set) var clicksPlayed = 0

    // Sensitivity
    @Published var gate: Double = 0.004 { didSet { analysisQueue.async { [g = gate] in self.engine?.settings.gate = Float(g) } } }

    // Fixtures
    @Published var recordingLabel = FixtureLabels.all[0]
    @Published private(set) var isRecording = false
    @Published private(set) var fixtures: [URL] = []

    // Audio-thread state (touched only on `analysisQueue`).
    private let analysisQueue = DispatchQueue(label: "guitarmaster.analysis", qos: .userInteractive)
    nonisolated(unsafe) private var engine: ListeningEngine?
    nonisolated(unsafe) private var strums = StrumCollector()
    nonisolated(unsafe) private var hostOrigin: UInt64?
    nonisolated(unsafe) private var expectedForAnalysis: ChordShape?
    nonisolated(unsafe) private var pendingClickHost: UInt64?
    nonisolated(unsafe) private var blankingEnabled = true
    nonisolated(unsafe) private var lastUIPush: UInt64 = 0

    private var source: AudioSource?
    /// The running source's sample rate, readable from the audio thread.
    private let sampleRateBox = AtomicDouble(48_000)
    private var metronomeTimer: Timer?
    private var cancellables: Set<AnyCancellable> = []

    init() {
        #if targetEnvironment(simulator)
        sourceKind = .mock
        #else
        sourceKind = .microphone
        #endif
        refreshFixtures()
        $expectedChord.sink { [weak self] shape in
            self?.analysisQueue.async { self?.expectedForAnalysis = shape }
            self?.verdict = nil
            self?.verdictDetail = ""
        }.store(in: &cancellables)
    }

    // MARK: Start / stop

    func toggleListening() async {
        if isListening { stop() } else { await start() }
    }

    func start() async {
        error = nil
        let source: AudioSource
        switch sourceKind {
        case .microphone:
            guard await AudioSessionController.requestMicrophone() else {
                error = "Microphone access is off. Turn it on in Settings → Guitar Master."
                return
            }
            do { try await AudioSessionController.activateForListening() } catch {
                self.error = error.localizedDescription
                return
            }
            source = MicrophoneSource()
        case .mock:
            source = MockAudioSource()
        case .fixture(let url):
            do { source = try FixtureAudioSource(url: url) } catch {
                self.error = error.localizedDescription
                return
            }
        }

        let gate = Float(gate)
        analysisQueue.sync {
            hostOrigin = nil
            strums = StrumCollector()
            pendingClickHost = nil
        }
        sampleRateBox.value = source.sampleRate
        do {
            try source.start { [weak self] samples, host in
                // Read the rate per chunk: the mic only knows its hardware rate once started.
                let rate = self?.sampleRateBox.value ?? 48_000
                self?.analysisQueue.async { self?.process(samples, host: host, sampleRate: rate, gate: gate) }
            }
            sampleRateBox.value = source.sampleRate
        } catch {
            self.error = error.localizedDescription
            return
        }
        self.source = source
        isListening = true
        recentNotes = []
        onsetCount = 0
        inputDescription = sourceKind == .microphone ? AudioSessionController.inputDescription : "\(source.name) · \(Int(source.sampleRate)) Hz"
        routeWarning = sourceKind == .microphone ? AudioSessionController.bluetoothRouteWarning : nil
    }

    func stop() {
        stopMetronome()
        if isRecording { stopRecording() }
        source?.stop()
        source = nil
        analysisQueue.async { self.engine = nil }
        isListening = false
        noteName = nil
        levelDB = -80
        if sourceKind == .microphone { AudioSessionController.deactivate() }
    }

    // MARK: Analysis (background)

    nonisolated private func process(_ samples: [Float], host: UInt64?, sampleRate: Double, gate: Float) {
        if engine == nil || engine?.sampleRate != sampleRate {
            var settings = ListeningEngine.Settings()
            settings.gate = gate
            let engine = ListeningEngine(sampleRate: sampleRate, settings: settings)
            engine.onFrame = { [weak self] frame in self?.handle(frame) }
            engine.onNote = { [weak self] event in self?.handle(event) }
            self.engine = engine
        }
        guard let engine else { return }
        if hostOrigin == nil, let host {
            hostOrigin = host - AVAudioTime.hostTime(forSeconds: engine.currentTime)
        }
        engine.feed(samples)
    }

    nonisolated private func hostTime(forEngineTime t: Double) -> UInt64? {
        hostOrigin.map { $0 + AVAudioTime.hostTime(forSeconds: max(0, t)) }
    }

    nonisolated private func engineTime(forHost host: UInt64) -> Double? {
        guard let origin = hostOrigin, host >= origin else { return nil }
        return AVAudioTime.seconds(forHostTime: host - origin)
    }

    nonisolated private func handle(_ frame: ListeningFrame) {
        guard let engine else { return }
        if frame.onset, let onsetTime = frame.onsetTime {
            let roundTrip: Double? = pendingClickHost.flatMap { click in
                guard let onsetHost = hostTime(forEngineTime: onsetTime), onsetHost > click else { return nil }
                let ms = AVAudioTime.seconds(forHostTime: onsetHost - click) * 1000
                return ms < 500 ? ms : nil
            }
            if roundTrip != nil { pendingClickHost = nil }
            Task { @MainActor in
                self.onsetCount += 1
                if let roundTrip { self.recordRoundTrip(roundTrip) }
            }
        }

        if let result = strums.update(frame, chromaPower: engine.lastChromaPower, binHz: engine.chromaBinHz) {
            let identified = ChromaMatcher.identify(result.observation)
            let judgement = expectedForAnalysis.map { ChromaMatcher.judge(result.observation, expected: $0) }
            Task { @MainActor in self.show(identified: identified?.shape.name, judgement: judgement) }
        }

        let now = mach_absolute_time()
        guard now - lastUIPush > AVAudioTime.hostTime(forSeconds: 1.0 / 30) else { return }
        lastUIPush = now
        let db = 20 * log10(max(Double(frame.rms), 1e-6))
        let pitch = frame.pitch
        let stable = frame.stableNote
        let raw = frame.rawNote
        Task { @MainActor in
            self.levelDB = db
            if let stable, let pitch, let raw, raw.midi == stable {
                self.noteName = Pitch.name(midi: stable)
                self.cents = raw.cents
                self.frequency = pitch.frequency
                self.clarity = pitch.clarity
            } else if stable == nil {
                self.noteName = nil
            }
        }
    }

    nonisolated private func handle(_ event: NoteEvent) {
        var delay: Double?
        if let onsetHost = hostTime(forEngineTime: event.onsetTime) {
            let now = mach_absolute_time()
            if now > onsetHost { delay = AVAudioTime.seconds(forHostTime: now - onsetHost) * 1000 }
        }
        let note = HeardNote(name: Pitch.name(midi: event.midi), cents: event.cents, onsetTime: event.onsetTime, delayMs: delay)
        Task { @MainActor in
            self.recentNotes.insert(note, at: 0)
            if self.recentNotes.count > 12 { self.recentNotes.removeLast() }
            if let delay { self.feedbackDelayMs = self.feedbackDelayMs.map { $0 * 0.7 + delay * 0.3 } ?? delay }
            if self.metronomeOn { self.notesDuringMetronome += 1 }
        }
    }

    private func show(identified: String?, judgement: ChromaMatcher.Judgement?) {
        heardChord = identified
        guard let judgement else { verdict = nil; verdictDetail = ""; return }
        verdict = judgement.verdict
        var parts = [String(format: "match %.2f", judgement.expectedScore)]
        if let rival = judgement.rival { parts.append(String(format: "next best %@ %.2f", rival.name, rival.score)) }
        if !judgement.silentStrings.isEmpty {
            parts.append("quiet: " + judgement.silentStrings.map { "string \(6 - $0)" }.joined(separator: ", "))
        }
        verdictDetail = parts.joined(separator: " · ")
    }

    // MARK: Latency test (mic only)

    /// Plays five clicks a second apart; each click's detected onset vs. when it left the speaker
    /// is the round trip our onset timestamps lag reality by (the calibration offset, design §5.5).
    func measureLatency() {
        guard let mic = source as? MicrophoneSource, !isMeasuringLatency else { return }
        roundTripMs = []
        isMeasuringLatency = true
        let wasBlanking = blankClicks
        analysisQueue.async { self.blankingEnabled = false }
        Task {
            for _ in 0..<5 {
                if let host = mic.playClick() { analysisQueue.async { self.pendingClickHost = host } }
                try? await Task.sleep(for: .seconds(1))
            }
            isMeasuringLatency = false
            analysisQueue.async { self.blankingEnabled = wasBlanking }
        }
    }

    private func recordRoundTrip(_ ms: Double) { roundTripMs.append(ms) }

    var roundTripSummary: String? {
        guard !roundTripMs.isEmpty else { return nil }
        let sorted = roundTripMs.sorted()
        return String(format: "%.0f ms median of %d (%.0f–%.0f)", sorted[sorted.count / 2], sorted.count, sorted.first!, sorted.last!)
    }

    // MARK: Metronome bleed test (mic only)

    var canUseSpeaker: Bool { source is MicrophoneSource }

    func toggleMetronome() {
        metronomeOn ? stopMetronome() : startMetronome()
    }

    private func startMetronome() {
        guard let mic = source as? MicrophoneSource else { return }
        notesDuringMetronome = 0
        clicksPlayed = 0
        metronomeOn = true
        let timer = Timer(timeInterval: 60 / max(30, bpm), repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick(mic) }
        }
        RunLoop.main.add(timer, forMode: .common)
        metronomeTimer = timer
        tick(mic)
    }

    private func tick(_ mic: MicrophoneSource) {
        guard let host = mic.playClick() else { return }
        clicksPlayed += 1
        analysisQueue.async {
            guard self.blankingEnabled, let t = self.engineTime(forHost: host) else { return }
            // Ignore the click itself: from just before it leaves the speaker until it has died away.
            self.engine?.blank((t - 0.01)...(t + 0.06))
        }
    }

    private func stopMetronome() {
        metronomeTimer?.invalidate()
        metronomeTimer = nil
        metronomeOn = false
    }

    // MARK: Fixtures

    func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        guard let mic = source as? MicrophoneSource else { return }
        do {
            try mic.startRecording(to: FixtureStore.newURL(label: recordingLabel))
            isRecording = true
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func stopRecording() {
        (source as? MicrophoneSource)?.stopRecording()
        isRecording = false
        refreshFixtures()
    }

    func refreshFixtures() { fixtures = FixtureStore.all() }

    func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        refreshFixtures()
    }
}

/// What to record for Phase 0 (plan: fixtures from Dan's acoustic).
enum FixtureLabels {
    static let all: [String] = [
        "open strings 6-1",
        "string 6 frets 0-5", "string 5 frets 0-5", "string 4 frets 0-5",
        "string 3 frets 0-5", "string 2 frets 0-5", "string 1 frets 0-5",
        "chord Em", "chord Am", "chord E", "chord A", "chord D", "chord G", "chord C", "chord Dm", "chord F",
        "near-miss G muted string", "near-miss C muted string", "near-miss wrong chord", "near-miss sloppy change",
        "strumming DDUUDU Em-C-G-D 80bpm",
        "noise TV on", "noise room silence",
    ]
}

/// A lock-protected Double shared with the audio thread.
final class AtomicDouble: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Double
    init(_ value: Double) { stored = value }
    var value: Double {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}
