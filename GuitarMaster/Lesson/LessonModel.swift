import AVFoundation
import Combine
import Foundation
import UIKit

/// Runs one lesson on screen: listening on the analysis queue, metronome and count-in for timed
/// steps, and (in the simulator) a synth guitar that plays along so every screen can be tried.
@MainActor
final class LessonModel: ObservableObject {
    let lesson: Lesson
    let guitar: Guitar

    @Published private(set) var engine: LessonEngine
    @Published private(set) var feedback: LessonFeedback?
    @Published private(set) var error: String?
    @Published private(set) var isListening = false

    // Timed steps
    @Published private(set) var timedState: TimedState = .idle
    @Published private(set) var beat: Int?
    // Live
    @Published private(set) var heardNote: String?
    @Published private(set) var heardCents: Double = 0
    @Published private(set) var levelDB: Double = -80

    enum TimedState: Equatable { case idle, countingIn, playing }

    private let input = AudioInput()
    nonisolated(unsafe) private var listener: LessonListener?
    nonisolated(unsafe) private var lastUIPush: Double = 0
    private var performer: Performer
    private var metronome: DispatchSourceTimer?
    private var gridStart: Double?
    private var startedAt = Date()
    private let haptics = UINotificationFeedbackGenerator()
    /// Simulator: chance the synth guitar fumbles first (shows wrong/close feedback).
    static var simulatedSlip = 0.15

    // Games
    @Published private(set) var remaining: Double?
    @Published private(set) var timeUp = false
    private var gameTimer: Timer?

    init(lesson: Lesson, guitar: Guitar, windowMs: Double = TimingGrade.learnMs, checksStrokes: Bool = false) {
        self.lesson = lesson
        self.guitar = guitar
        var engine = LessonEngine(lesson: lesson, guitar: guitar)
        engine.windowMs = windowMs
        engine.checksStrokes = checksStrokes
        self.engine = engine
        performer = Performer(guitar: guitar, slip: Self.simulatedSlip, seed: UInt64(abs(lesson.id.hashValue % 10_000)) + 1)
    }

    var isFinished: Bool { engine.isFinished }
    var elapsed: Double { Date().timeIntervalSince(startedAt) }
    var isSimulated: Bool { AudioInput.isSimulated }

    // MARK: Lifecycle

    func start() async {
        guard !isListening else { return }
        startedAt = Date()
        let lessonEngine = engine
        do {
            try await input.start { [weak self] samples, rate in
                guard let self else { return }
                if self.listener == nil {
                    let listener = LessonListener(lesson: lessonEngine, sampleRate: rate)
                    listener.onFeedback = { [weak self] f in self?.received(f) }
                    listener.onFrame = { [weak self] frame in self?.frame(frame) }
                    self.listener = listener
                }
                self.listener?.feed(samples)
            }
            isListening = true
            stepBegan()
            startGameTimer()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func stop() {
        gameTimer?.invalidate()
        gameTimer = nil
        stopMetronome()
        input.stop()
        isListening = false
        let q = input.queue
        q.async { [weak self] in self?.listener = nil }
    }

    /// Games: steps cleared so far.
    var score: Int { engine.outcomes.prefix(engine.stepIndex).filter { $0.correct > 0 }.count }

    private func startGameTimer() {
        guard let limit = lesson.timeLimit else { return }
        let end = Date().addingTimeInterval(limit)
        remaining = limit
        gameTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let left = max(0, end.timeIntervalSinceNow)
                self.remaining = left
                if left == 0 {
                    self.gameTimer?.invalidate()
                    self.timeUp = true
                }
            }
        }
    }

    // MARK: Actions

    func continueInfo() { mutateEngine { $0.continueInfo() } }

    func skip() {
        stopMetronome()
        mutateEngine { $0.skip() }
    }

    /// "Hear it": plays the target; grading ignores the speaker while it sounds.
    func playDemo() {
        guard let step = engine.currentStep else { return }
        var demoPerformer = Performer(guitar: guitar)
        guard let samples = demoPerformer.demo(for: step) else { return }
        if let range = input.playDemo(samples) {
            input.queue.async { [weak self] in self?.listener?.engine.blank(range) }
        }
    }

    var canDemo: Bool {
        guard !lesson.isGame else { return false }
        return switch engine.currentStep {
        case .note, .chord, .melody: true
        default: false
        }
    }

    /// Timed steps: count in four clicks, then play.
    func startTimed() {
        guard engine.currentStep?.isTimed == true, timedState == .idle, let bpm = engine.currentBPM else { return }
        timedState = .countingIn
        let beatDur = 60 / bpm
        var count = 0
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.1, repeating: beatDur, leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let t = self.input.playClick()
                if !self.isSimulated {
                    self.input.queue.async { [weak self] in self?.listener?.engine.blank((t - 0.01)...(t + 0.04)) }
                }
                if count == 0 {
                    let start = t + 4 * beatDur
                    self.gridStart = start
                    WatchLink.shared.startMetronome(bpm: bpm, at: Date().addingTimeInterval(t - self.input.now))
                    self.scheduleBackingTrack(at: start)
                    self.input.queue.async { [weak self] in self?.listener?.update { $0.startGrid(at: start) } }
                    if self.isSimulated, let step = self.engine.currentStep {
                        for clip in self.performer.clips(for: step) { self.input.play(clip.samples, at: start + clip.offset) }
                    }
                }
                self.beat = count - 4
                if count == 4 { self.timedState = .playing }
                if count % 4 == 0 { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                count += 1
            }
        }
        metronome = timer
        timer.resume()
    }

    /// Backing track under a chord grid step, only through headphones (a speaker would reach the mic).
    private func scheduleBackingTrack(at start: Double) {
        guard BackingTrackSettings.inLessons, BackingTrackSettings.headphonesConnected, let bpm = engine.currentBPM else { return }
        let track = BackingTrack()
        let samples: [Float]
        switch engine.currentStep {
        case .chordChanges(let chords, let beatsPerChord, _, _):
            samples = track.render(chords: chords, beatsPerBar: beatsPerChord, bars: engine.totalBeats / max(1, beatsPerChord), bpm: bpm)
        case .strumming(_, let chords, _):
            samples = track.render(chords: chords, bars: engine.totalBeats / 4, bpm: bpm)
        default:
            return
        }
        input.play(samples, at: start - AVAudioSession.sharedInstance().outputLatency)
    }

    private func stopMetronome() {
        if metronome != nil { WatchLink.shared.stopMetronome() }
        metronome?.cancel()
        metronome = nil
        timedState = .idle
        beat = nil
        gridStart = nil
    }

    private func mutateEngine(_ change: @escaping (inout LessonEngine) -> Void) {
        let before = engine.stepIndex
        input.queue.async { [weak self] in
            guard let self, let listener = self.listener else { return }
            listener.update(change)
            let snapshot = listener.lesson
            Task { @MainActor in
                self.engine = snapshot
                if snapshot.stepIndex != before { self.feedback = nil; self.stepBegan() }
            }
        }
    }

    // MARK: From the analysis queue

    nonisolated private func received(_ feedback: LessonFeedback) {
        guard let snapshot = listener?.lesson else { return }
        Task { @MainActor in
            self.engine = snapshot
            self.feedback = feedback
            switch feedback.grade {
            case .right: if feedback.advanced { self.haptics.notificationOccurred(.success) }
            case .wrong: self.haptics.notificationOccurred(.warning)
            case .close: break
            }
            if feedback.advanced {
                self.stopMetronome()
                self.stepBegan()
            }
        }
    }

    nonisolated private func frame(_ frame: ListeningFrame) {
        guard frame.time - lastUIPush > 1.0 / 30 else { return }
        lastUIPush = frame.time
        let db = 20 * log10(max(Double(frame.rms), 1e-6))
        let note: (String, Double)? = frame.stableNote.flatMap { stable in
            frame.rawNote.flatMap { $0.midi == stable ? (Pitch.name(midi: stable), $0.cents) : nil }
        }
        let beatTime = frame.time
        Task { @MainActor in
            self.levelDB = db
            self.heardNote = note?.0
            if let cents = note?.1 { self.heardCents = cents }
            if self.timedState == .playing, let start = self.gridStart, let bpm = self.engine.currentBPM {
                self.beat = Int(floor((beatTime - start) / (60 / bpm)))
            }
        }
    }

    // MARK: Steps

    private func stepBegan() {
        guard let step = engine.currentStep else { return }
        guard isSimulated, !step.isTimed else { return }
        // Simulator: the synth guitar plays the untimed step after a short pause.
        let now = input.now
        for clip in performer.clips(for: step, delay: 1.2) { input.play(clip.samples, at: now + clip.offset) }
    }
}
