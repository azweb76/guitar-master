import Foundation

/// Glue between the listening engine and a lesson: routes notes, strums, onsets and tuner readings
/// to `LessonEngine` depending on what the current step wants. Not thread-safe: feed it from one queue.
final class LessonListener {
    let engine: ListeningEngine
    private(set) var lesson: LessonEngine
    private var strums = StrumCollector()

    /// Called on the feeding queue with each piece of feedback.
    var onFeedback: ((LessonFeedback) -> Void)?
    /// Every analysis frame (tuner, level meter).
    var onFrame: ((ListeningFrame) -> Void)?

    init(lesson: LessonEngine, sampleRate: Double, settings: ListeningEngine.Settings = .init()) {
        self.lesson = lesson
        var settings = settings
        settings.gate = Float(lesson.guitar.sensitivityGate)
        settings.referenceHz = lesson.guitar.referenceHz
        engine = ListeningEngine(sampleRate: sampleRate, settings: settings)
        engine.onFrame = { [weak self] in self?.frame($0) }
        engine.onNote = { [weak self] in self?.note($0) }
    }

    func feed(_ samples: [Float]) { engine.feed(samples) }

    /// Lesson actions from the screen (Continue, Skip, start the grid).
    func update(_ change: (inout LessonEngine) -> Void) { change(&lesson) }

    private func emit(_ feedback: LessonFeedback?) {
        guard let feedback else { return }
        if feedback.advanced { strums = StrumCollector() }
        onFeedback?(feedback)
    }

    private func frame(_ frame: ListeningFrame) {
        onFrame?(frame)
        guard let step = lesson.currentStep else { return }
        if step.needsChords {
            if let strum = strums.update(frame, chromaPower: engine.lastChromaPower, binHz: engine.chromaBinHz) {
                if case .strumming = step, lesson.checksStrokes, let direction = stroke(at: strum.onsetTime) {
                    emit(lesson.handle(stroke: direction.stroke, confidence: direction.confidence, onsetTime: strum.onsetTime))
                }
                emit(lesson.handle(strum: strum.observation, onsetTime: strum.onsetTime))
            }
        }
        if case .strumming = step, frame.onset, let t = frame.onsetTime {
            emit(lesson.handle(onset: t))
        }
        if case .tuneUp = step, let raw = frame.rawNote, frame.stableNote == raw.midi {
            emit(lesson.handle(tunerMidi: raw.midi, cents: raw.cents))
        }
        emit(lesson.tick(now: frame.time))
    }

    /// Strum direction for the strum at `onsetTime`, using the chord the lesson expects there.
    private func stroke(at onsetTime: Double) -> StrokeDetector.Result? {
        guard let start = lesson.gridStart, let bpm = lesson.currentBPM,
              let name = lesson.chord(atBeat: Int((onsetTime - start) / (60 / bpm))), let shape = ChordShape.named(name, on: lesson.guitar.tuning),
              let clip = engine.samples(from: onsetTime - 0.1, to: onsetTime + 0.2) else { return nil }
        return StrokeDetector.detect(clip, sampleRate: engine.sampleRate, frequencies: StrokeDetector.frequencies(for: shape, guitar: lesson.guitar))
    }

    private func note(_ event: NoteEvent) {
        guard let step = lesson.currentStep, !step.needsChords else { return }
        emit(lesson.handle(note: event))
    }
}
