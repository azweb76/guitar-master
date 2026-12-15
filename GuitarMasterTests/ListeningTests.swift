import XCTest
@testable import GuitarMaster

/// Listening engine on synthesised guitar audio. These prove the pipeline works; the real
/// accuracy bar comes from fixtures recorded on a real acoustic (plan: Phase 0 go/no-go).
final class ListeningTests: XCTestCase {
    let sr = 48_000.0

    private func events(for samples: [Float], configure: (ListeningEngine) -> Void = { _ in }) -> [NoteEvent] {
        let engine = ListeningEngine(sampleRate: sr)
        var events: [NoteEvent] = []
        engine.onNote = { events.append($0) }
        configure(engine)
        engine.feed(samples)
        return events
    }

    // MARK: Pitch detector

    func testDetectorFindsPureTonesAcrossTheNeck() throws {
        let detector = PitchDetector(sampleRate: sr)
        let synth = GuitarSynth(sampleRate: sr)
        for midi in 38...88 {
            let f = Pitch.frequency(midi: Double(midi))
            let frame = Array(synth.tone(frequency: f, duration: 0.05, partials: [1, 0.5, 0.3]).prefix(2048))
            let estimate = try XCTUnwrap(detector.estimate(frame), "no pitch for \(Pitch.name(midi: midi))")
            XCTAssertEqual(Pitch.midi(frequency: estimate.frequency), Double(midi), accuracy: 0.05, Pitch.name(midi: midi))
            XCTAssertGreaterThan(estimate.clarity, 0.9)
        }
    }

    func testWeakFundamentalLowEIsNotAnOctaveHigh() {
        // Acoustic low E: the 2nd harmonic louder than the fundamental (design §5.6).
        let detector = PitchDetector(sampleRate: sr)
        let synth = GuitarSynth(sampleRate: sr)
        let frame = Array(synth.tone(frequency: Pitch.frequency(midi: 40), duration: 0.05, partials: [0.4, 1, 0.7, 0.5, 0.3]).prefix(2048))
        let estimate = try? XCTUnwrap(detector.estimate(frame))
        XCTAssertEqual(estimate.map { Pitch.nearest(frequency: $0.frequency).midi }, 40)
    }

    func testNoiseHasNoPitch() {
        var synth = GuitarSynth(sampleRate: sr)
        let detector = PitchDetector(sampleRate: sr)
        XCTAssertNil(detector.estimate(Array(synth.noise(duration: 0.05, amplitude: 0.3).prefix(2048))))
    }

    // MARK: Engine

    func testEveryStringFretsZeroToFiveGivesOneCorrectNote() {
        var synth = GuitarSynth(sampleRate: sr)
        for open in Tuning.standard.strings {
            for fret in 0...5 {
                let midi = open + fret
                var timeline = Timeline(sampleRate: sr, duration: 1.4)
                timeline.add(synth.pluck(frequency: Pitch.frequency(midi: Double(midi)), duration: 1.0, fundamentalWeight: midi < 50 ? 0.4 : 1), at: 0.2)
                let heard = events(for: timeline.samples)
                XCTAssertEqual(heard.map(\.midi), [midi], Pitch.name(midi: midi))
                if let first = heard.first {
                    XCTAssertEqual(first.onsetTime, 0.2, accuracy: 0.03, "onset for \(Pitch.name(midi: midi))")
                    XCTAssertLessThan(abs(first.cents), 25)
                }
            }
        }
    }

    func testRepluckingTheSameNoteCountsTwice() {
        var synth = GuitarSynth(sampleRate: sr)
        var timeline = Timeline(sampleRate: sr, duration: 2)
        let g = Pitch.frequency(midi: 55)
        timeline.add(synth.pluck(frequency: g, duration: 0.8), at: 0.2)
        timeline.add(synth.pluck(frequency: g, duration: 0.8, amplitude: 0.7), at: 0.9)
        let heard = events(for: timeline.samples)
        XCTAssertEqual(heard.map(\.midi), [55, 55])
        XCTAssertEqual(heard.last?.onsetTime ?? 0, 0.9, accuracy: 0.03)
    }

    func testMelodyTimingAndNotes() {
        var synth = GuitarSynth(sampleRate: sr)
        let melody = ["E4", "E4", "F4", "G4", "G4", "F4", "E4", "D4"].compactMap(Pitch.parse)
        var timeline = Timeline(sampleRate: sr, duration: 5)
        for (i, midi) in melody.enumerated() {
            timeline.add(synth.pluck(frequency: Pitch.frequency(midi: Double(midi)), duration: 0.6), at: 0.3 + Double(i) * 0.5)
        }
        let heard = events(for: timeline.samples)
        XCTAssertEqual(heard.map(\.midi), melody)
        for (i, e) in heard.enumerated() { XCTAssertEqual(e.onsetTime, 0.3 + Double(i) * 0.5, accuracy: 0.03) }
    }

    func testOverlappingNotesDontRetrigger() {
        // Legato melody: each note still ringing when the next starts (like the mock guitar).
        var synth = GuitarSynth(sampleRate: sr)
        let melody = ["E4", "E4", "F4", "G4", "G4", "F4", "E4", "D4", "C4", "C4", "D4", "E4"].compactMap(Pitch.parse)
        var timeline = Timeline(sampleRate: sr, duration: 6)
        for (i, midi) in melody.enumerated() {
            timeline.add(synth.pluck(frequency: Pitch.frequency(midi: Double(midi)), duration: 0.6), at: 0.3 + Double(i) * 0.4)
        }
        XCTAssertEqual(events(for: timeline.samples).map(\.midi), melody)
    }

    func testNoiseAndSilenceMakeNoNotes() {
        var synth = GuitarSynth(sampleRate: sr)
        XCTAssertTrue(events(for: synth.noise(duration: 2, amplitude: 0.05)).isEmpty)
        XCTAssertTrue(events(for: [Float](repeating: 0, count: Int(sr))).isEmpty)
    }

    func testMetronomeClicksAreIgnoredWhenBlanked() {
        var synth = GuitarSynth(sampleRate: sr)
        var timeline = Timeline(sampleRate: sr, duration: 4)
        let clickTimes = stride(from: 0.25, to: 3.8, by: 0.5).map { $0 }
        for t in clickTimes { timeline.add(synth.click(), at: t) }
        // Clicks have no pitch, so even unblanked they must not become notes …
        XCTAssertTrue(events(for: timeline.samples).isEmpty)
        // … and with blanking they don't even count as plucks.
        let engine = ListeningEngine(sampleRate: sr)
        var onsets = 0
        engine.onFrame = { if $0.onset { onsets += 1 } }
        for t in clickTimes { engine.blank((t - 0.01)...(t + 0.06)) }
        engine.feed(timeline.samples)
        XCTAssertEqual(onsets, 0)
    }

    func testRealTimeBudget() {
        var synth = GuitarSynth(sampleRate: sr)
        let audio = synth.noise(duration: 10, amplitude: 0.05)
        let engine = ListeningEngine(sampleRate: sr)
        let start = Date()
        engine.feed(audio)
        // 10 s of audio must analyse far faster than real time (it runs on the phone, mid-lesson).
        XCTAssertLessThan(Date().timeIntervalSince(start), 2.0)
    }
}
