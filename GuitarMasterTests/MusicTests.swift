import XCTest
@testable import GuitarMaster

final class MusicTests: XCTestCase {
    func testPitchRoundTrip() {
        XCTAssertEqual(Pitch.frequency(midi: 69), 440, accuracy: 1e-9)
        XCTAssertEqual(Pitch.frequency(midi: 40), 82.407, accuracy: 0.001)   // low E
        let near = Pitch.nearest(frequency: 446)
        XCTAssertEqual(near.midi, 69)
        XCTAssertEqual(near.cents, 23.4, accuracy: 0.1)
        XCTAssertEqual(Pitch.name(midi: 40), "E2")
        XCTAssertEqual(Pitch.parse("E2"), 40)
        XCTAssertEqual(Pitch.parse("F#3"), 54)
        XCTAssertEqual(Pitch.parse("Bb4"), 70)
    }

    func testChordShapeNotes() {
        XCTAssertEqual(ChordShape.g.notes(on: .standard), [43, 47, 50, 55, 59, 67])
        XCTAssertEqual(ChordShape.c.bassPitchClass(on: .standard), 0)
        XCTAssertEqual(ChordShape.am.bassPitchClass(on: .standard), 9)
        // A capo moves everything up.
        XCTAssertEqual(ChordShape.em.notes(on: .standard, capo: 2).first, 42)
    }

    func testRecognizesKnownTunings() {
        for tuning in Tuning.known {
            let freqs = tuning.strings.map { Pitch.frequency(midi: Double($0)) }
            let result = TuningRecognizer.recognize(frequencies: freqs)
            XCTAssertEqual(result?.tuning, tuning, tuning.name)
            XCTAssertEqual(result?.isKnown, true)
            XCTAssertEqual(result?.referenceHz ?? 0, 440, accuracy: 0.01)
        }
    }

    func testSlightlyOutOfTuneIsStillStandard() {
        let cents: [Double] = [8, -6, 4, -9, 3, 0]
        let freqs = zip(Tuning.standard.strings, cents).map { Pitch.frequency(midi: Double($0) + $1 / 100) }
        XCTAssertEqual(TuningRecognizer.recognize(frequencies: freqs)?.tuning, .standard)
    }

    func testGuitarTunedToItself() {
        // Every string ~30 cents flat: standard tuning at a lower reference pitch, not a new tuning.
        let freqs = Tuning.standard.strings.map { Pitch.frequency(midi: Double($0) - 0.3) }
        let result = TuningRecognizer.recognize(frequencies: freqs)
        XCTAssertEqual(result?.tuning, .standard)
        XCTAssertEqual(result?.sharedOffsetCents ?? 0, -30, accuracy: 1)
        XCTAssertEqual(result?.referenceHz ?? 0, 432.4, accuracy: 0.5)
    }

    func testCustomTuningIsNamedByItsNotes() {
        let custom = [38, 45, 50, 55, 59, 62]   // D A D G B D ("double drop D")
        let result = TuningRecognizer.recognize(frequencies: custom.map { Pitch.frequency(midi: Double($0)) })
        XCTAssertEqual(result?.isKnown, false)
        XCTAssertEqual(result?.tuning.name, "D A D G B D")
        XCTAssertEqual(result?.suspiciousStrings, [])
    }

    func testOctaveErrorOnALowStringIsFlagged() {
        var strings = Tuning.standard.strings
        strings[1] += 12   // A string heard an octave high: no longer above the D string
        let result = TuningRecognizer.recognize(frequencies: strings.map { Pitch.frequency(midi: Double($0)) })
        XCTAssertEqual(result?.suspiciousStrings.contains(2), true)
    }
}
