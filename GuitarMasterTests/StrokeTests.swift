import XCTest
@testable import GuitarMaster

/// Strum direction from string order (design §5.4).
final class StrokeTests: XCTestCase {
    let sr = 48_000.0

    private func detect(_ shape: ChordShape, upstroke: Bool, spread: Double = 0.012, seed: UInt64 = 1) -> StrokeDetector.Result? {
        var synth = GuitarSynth(sampleRate: sr, seed: seed)
        let engine = ListeningEngine(sampleRate: sr)
        var onset: Double?
        engine.onFrame = { f in if onset == nil, let t = f.onsetTime { onset = t } }
        var tl = Timeline(sampleRate: sr, duration: 1.0)
        tl.add(synth.strum(shape, duration: 0.8, spread: spread, upstroke: upstroke), at: 0.3)
        engine.feed(tl.samples)
        guard let t = onset, let clip = engine.samples(from: t - 0.1, to: t + 0.2) else { return nil }
        return StrokeDetector.detect(clip, sampleRate: sr, frequencies: StrokeDetector.frequencies(for: shape, guitar: .starter))
    }

    func testDownAndUpAreToldApartForEveryOpenChord() {
        var wrong: [String] = []
        for shape in ChordShape.openChords {
            for up in [false, true] {
                let r = detect(shape, upstroke: up)
                if r?.stroke != (up ? .up : .down) { wrong.append("\(shape.name) \(up ? "up" : "down"): \(String(describing: r))") }
            }
        }
        XCTAssertTrue(wrong.isEmpty, wrong.joined(separator: "; "))
    }

    func testFasterStrumMostlyWorks() {
        // 40 ms across six strings. Measured on the synth: 60 ms 100 %, 40 ms 98 %, 30 ms 89 %,
        // 20 ms 80 % — good enough to coach with, so lessons treat it as advice, never a fail.
        var right = 0
        for shape in ChordShape.openChords {
            if detect(shape, upstroke: false, spread: 0.008)?.stroke == .down { right += 1 }
            if detect(shape, upstroke: true, spread: 0.008)?.stroke == .up { right += 1 }
        }
        XCTAssertGreaterThanOrEqual(right, 17)
    }

    func testSingleNoteHasNoDirection() {
        XCTAssertNil(StrokeDetector.detect([Float](repeating: 0, count: 8000), sampleRate: sr, frequencies: [82, nil, nil, nil, nil, nil]))
    }
}

final class StrokeLessonTests: XCTestCase {
    /// Slow down-up eighths with each strum let go before the next (what the detector handles well).
    private func play(upstrokes: Bool) -> (LessonEngine, [LessonFeedback]) {
        let sr = 48_000.0
        let lesson = Lesson(id: "t", title: "t", summary: "", steps: [.strumming(pattern: .eighths, chords: ["G"], bpm: 40)])
        var engine = LessonEngine(lesson: lesson, guitar: .starter)
        engine.checksStrokes = true
        let listener = LessonListener(lesson: engine, sampleRate: sr)
        var feedback: [LessonFeedback] = []
        listener.onFeedback = { feedback.append($0) }
        listener.update { $0.startGrid(at: 1) }
        var synth = GuitarSynth(sampleRate: sr, seed: 3)
        let slot = 60 / 40.0 / 2
        var tl = Timeline(sampleRate: sr, duration: 1 + 16 * slot + 1.5)
        for s in 0..<16 {
            tl.add(synth.strum(.g, duration: slot - 0.1, spread: 0.011, upstroke: upstrokes && s % 2 == 1), at: 1 + Double(s) * slot)
        }
        listener.feed(tl.samples)
        return (listener.lesson, feedback)
    }

    func testDownUpPlayedRightScoresWell() {
        let (engine, _) = play(upstrokes: true)
        XCTAssertTrue(engine.isFinished)
        XCTAssertGreaterThanOrEqual(engine.result.strokeAccuracy ?? 0, 0.8, "\(engine.result)")
    }

    func testAllDownstrokesGetUpstrokeHints() {
        let (engine, feedback) = play(upstrokes: false)
        XCTAssertGreaterThanOrEqual(feedback.filter { $0.message == "That one's an upstroke" }.count, 5, "\(feedback.map(\.message))")
        XCTAssertLessThan(engine.result.strokeAccuracy ?? 1, 0.7)
    }

    func testOffByDefault() {
        XCTAssertFalse(LessonEngine(lesson: Curriculum.lesson(id: "strum-folk")!, guitar: .starter).checksStrokes)
    }
}
