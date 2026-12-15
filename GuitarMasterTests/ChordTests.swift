import XCTest
@testable import GuitarMaster

/// Chord judging on synthesised strums (design §5.3). Synthesised strings are cleaner than a real
/// acoustic in some ways and harsher in others (very weak low fundamentals), so the bars here are
/// "the pipeline works"; the go/no-go bar (≥ 90 % right, ≤ 5 % false right) is measured on fixtures.
final class ChordTests: XCTestCase {
    let sr = 48_000.0

    /// Strum at 0.2 s and collect the observation the way the app does.
    private func observe(_ clip: [Float]) -> ChromaMatcher.Observation? {
        let engine = ListeningEngine(sampleRate: sr)
        var collector = StrumCollector()
        var result: ChromaMatcher.Observation?
        engine.onFrame = { frame in
            if let r = collector.update(frame, chromaPower: engine.lastChromaPower, binHz: engine.chromaBinHz), result == nil {
                result = r.observation
            }
        }
        var timeline = Timeline(sampleRate: sr, duration: 1.8)
        timeline.add(clip, at: 0.2)
        engine.feed(timeline.samples)
        return result
    }

    func testTemplatesDiffer() {
        for a in ChordShape.openChords {
            for b in ChordShape.openChords where a != b {
                let cos = ChromaMatcher.template(for: a, tuning: .standard).cosine(ChromaMatcher.template(for: b, tuning: .standard))
                XCTAssertLessThan(cos, 0.97, "\(a.name) vs \(b.name)")
            }
        }
    }

    func testEveryOpenChordIsAcceptedAsItself() throws {
        var synth = GuitarSynth(sampleRate: sr)
        for shape in ChordShape.openChords {
            let o = try XCTUnwrap(observe(synth.strum(shape)), "no strum observed for \(shape.name)")
            let j = ChromaMatcher.judge(o, expected: shape)
            XCTAssertNotEqual(j.verdict, .wrong, "\(shape.name): score \(j.expectedScore), rival \(j.rival?.name ?? "-") \(j.rival?.score ?? 0)")
        }
    }

    func testWrongChordsAreRarelyAccepted() throws {
        var synth = GuitarSynth(sampleRate: sr)
        var falseAccepts: [String] = []
        var pairs = 0
        for played in ChordShape.openChords {
            let o = try XCTUnwrap(observe(synth.strum(played)))
            for expected in ChordShape.openChords where expected != played {
                pairs += 1
                if ChromaMatcher.judge(o, expected: expected).verdict != .wrong { falseAccepts.append("\(played.name)→\(expected.name)") }
            }
        }
        // Go/no-go bar is ≤ 5 % on real recordings; synthetic audio must at least meet it.
        XCTAssertLessThanOrEqual(Double(falseAccepts.count) / Double(pairs), 0.05, "accepted: \(falseAccepts)")
    }

    func testGAndEmAreToldApart() throws {
        var synth = GuitarSynth(sampleRate: sr)
        let g = try XCTUnwrap(observe(synth.strum(.g)))
        XCTAssertEqual(ChromaMatcher.judge(g, expected: .em).verdict, .wrong)
        let em = try XCTUnwrap(observe(synth.strum(.em)))
        XCTAssertEqual(ChromaMatcher.judge(em, expected: .g).verdict, .wrong)
    }

    func testMutedStringMakesItClose() throws {
        var synth = GuitarSynth(sampleRate: sr)
        // C with the G string (string 3, index 3) muted: a judgeable string (not hidden under a harmonic).
        let o = try XCTUnwrap(observe(synth.strum(.c, muted: [3])))
        let j = ChromaMatcher.judge(o, expected: .c)
        XCTAssertEqual(j.silentStrings, [3])
        XCTAssertNotEqual(j.verdict, .right)
    }

    func testRingingSingleStringsAreNotNamedAsAChord() {
        // Open E, A, D plucked one after another and left ringing (the mock's opening).
        var synth = GuitarSynth(sampleRate: sr)
        var timeline = Timeline(sampleRate: sr, duration: 3.2)
        for (i, midi) in [40, 45, 50, 55].enumerated() {
            timeline.add(synth.pluck(frequency: Pitch.frequency(midi: Double(midi)), duration: 0.9, fundamentalWeight: midi < 50 ? 0.5 : 1), at: 0.5 + Double(i) * 0.8)
        }
        let engine = ListeningEngine(sampleRate: sr)
        var collector = StrumCollector()
        var named: [String] = []
        engine.onFrame = { frame in
            if let r = collector.update(frame, chromaPower: engine.lastChromaPower, binHz: engine.chromaBinHz),
               let id = ChromaMatcher.identify(r.observation) { named.append(id.shape.name) }
        }
        engine.feed(timeline.samples)
        XCTAssertEqual(named, [])
    }

    func testStrumCollectorFindsEachStrum() {
        var synth = GuitarSynth(sampleRate: sr)
        var timeline = Timeline(sampleRate: sr, duration: 5)
        let times = [0.3, 1.5, 2.7, 3.9]
        for (t, shape) in zip(times, [ChordShape.g, .c, .d, .g]) { timeline.add(synth.strum(shape, duration: 1.1), at: t) }
        let engine = ListeningEngine(sampleRate: sr)
        var collector = StrumCollector()
        var onsets: [Double] = []
        engine.onFrame = { frame in
            if let r = collector.update(frame, chromaPower: engine.lastChromaPower, binHz: engine.chromaBinHz) { onsets.append(r.onsetTime) }
        }
        engine.feed(timeline.samples)
        XCTAssertEqual(onsets.count, 4)
        for (heard, actual) in zip(onsets, times) { XCTAssertEqual(heard, actual, accuracy: 0.03) }
    }
}
