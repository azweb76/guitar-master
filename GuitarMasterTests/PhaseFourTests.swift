import XCTest
@testable import GuitarMaster

final class PhaseFourTests: XCTestCase {
    func testMetronomeCommandRoundTrip() {
        let start = MetronomeCommand.start(bpm: 96, beatsPerBar: 3, at: Date(timeIntervalSince1970: 1_800_000_000.25))
        XCTAssertEqual(MetronomeCommand(message: start.message), start)
        XCTAssertEqual(MetronomeCommand(message: MetronomeCommand(action: .stop).message)?.action, .stop)
        XCTAssertNil(MetronomeCommand(message: ["hello": 1]))
    }

    func testMetronomeClock() {
        let clock = MetronomeClock(bpm: 120, beatsPerBar: 4, startAt: 100)
        XCTAssertEqual(clock.nextBeat(after: 90).index, 0, "never before beat 0")
        XCTAssertEqual(clock.nextBeat(after: 100.1).index, 1)
        XCTAssertEqual(clock.nextBeat(after: 100.1).time, 100.5, accuracy: 1e-9)
        XCTAssertEqual(clock.nextBeat(after: 102).index, 4)
        XCTAssertTrue(clock.isDownbeat(4))
        XCTAssertFalse(clock.isDownbeat(5))
    }

    func testBassRoots() {
        XCTAssertEqual(BackingTrack.root(of: "E"), 28)
        XCTAssertEqual(BackingTrack.root(of: "Am"), 33)
        XCTAssertEqual(BackingTrack.root(of: "D7"), 38)
        XCTAssertEqual(BackingTrack.root(of: "C"), 36)
        XCTAssertEqual(BackingTrack.root(of: "F#m"), 30)
        XCTAssertEqual(BackingTrack.root(of: "Bb"), 34)
        XCTAssertNil(BackingTrack.root(of: "H"))
        for p in BackingTrack.progressions { for c in p.chords { XCTAssertNotNil(BackingTrack.root(of: c), c) } }
    }

    func testRenderLengthAndLevel() {
        let track = BackingTrack()
        let samples = track.render(chords: ["G", "C"], bars: 4, bpm: 120)
        XCTAssertEqual(samples.count, Int(8 * 48_000) + 48_000)
        XCTAssertLessThanOrEqual(samples.map(abs).max() ?? 2, 1)
        XCTAssertGreaterThan(samples.map(abs).max() ?? 0, 0.1)
    }

    func testDrumsLandOnTheBeat() {
        var track = BackingTrack()
        track.bass = false
        let sr = 48_000.0, bpm = 100.0
        let samples = track.render(chords: ["A"], bars: 2, bpm: bpm)
        // Energy in the first 30 ms after each beat beats the 30 ms just before it.
        for beat in 1..<8 {
            let t = Int(Double(beat) * 60 / bpm * sr)
            let w = Int(0.03 * sr)
            let after = samples[t..<(t + w)].reduce(0) { $0 + Double($1 * $1) }
            let before = samples[(t - w)..<t].reduce(0) { $0 + Double($1 * $1) }
            XCTAssertGreaterThan(after, before * 2, "beat \(beat)")
        }
    }

    func testBassPlaysTheRoot() {
        var track = BackingTrack()
        track.drums = false
        let sr = 48_000.0
        let samples = track.render(chords: ["A"], bars: 1, bpm: 60)
        let window = Array(samples[Int(0.2 * sr)..<Int(0.2 * sr) + 8192])
        guard let hz = PitchDetector(sampleRate: sr, minFrequency: 40).estimate(window)?.frequency else { return XCTFail("no pitch") }
        XCTAssertEqual(Pitch.midi(frequency: hz), 33, accuracy: 0.3, "A1")
    }

    func testActivityTargets() {
        XCTAssertEqual(PracticeActivityController.target(for: .chord(name: "G", prompt: nil)), "G chord")
        XCTAssertEqual(PracticeActivityController.target(for: .note(midi: 64, position: nil, prompt: nil)), "Play E")
        XCTAssertEqual(PracticeActivityController.target(for: .chordChanges(chords: ["G", "G", "C", "G"], beatsPerChord: 4, bars: 4, bpm: 60)), "G → C → G")
        XCTAssertEqual(PracticeActivityController.target(for: nil), "Done")
    }
}
