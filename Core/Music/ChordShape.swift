import Foundation

/// A fretted chord shape: one entry per string, 6th string first. `nil` = string not played.
struct ChordShape: Codable, Hashable, Sendable, Identifiable {
    var name: String
    var frets: [Int?]
    var id: String { name }

    /// Sounding MIDI notes on a tuning (with an optional capo).
    func notes(on tuning: Tuning, capo: Int = 0) -> [Int] {
        zip(tuning.strings, frets).compactMap { open, fret in fret.map { open + capo + $0 } }
    }

    func pitchClasses(on tuning: Tuning, capo: Int = 0) -> Set<Int> {
        Set(notes(on: tuning, capo: capo).map(Pitch.pitchClass))
    }

    /// Lowest sounding note's pitch class (the bass).
    func bassPitchClass(on tuning: Tuning, capo: Int = 0) -> Int? {
        notes(on: tuning, capo: capo).min().map(Pitch.pitchClass)
    }
}

extension ChordShape {
    static let em = ChordShape(name: "Em", frets: [0, 2, 2, 0, 0, 0])
    static let am = ChordShape(name: "Am", frets: [nil, 0, 2, 2, 1, 0])
    static let e = ChordShape(name: "E", frets: [0, 2, 2, 1, 0, 0])
    static let a = ChordShape(name: "A", frets: [nil, 0, 2, 2, 2, 0])
    static let d = ChordShape(name: "D", frets: [nil, nil, 0, 2, 3, 2])
    static let g = ChordShape(name: "G", frets: [3, 2, 0, 0, 0, 3])
    static let c = ChordShape(name: "C", frets: [nil, 3, 2, 0, 1, 0])
    static let dm = ChordShape(name: "Dm", frets: [nil, nil, 0, 2, 3, 1])
    static let f = ChordShape(name: "F", frets: [1, 3, 3, 2, 1, 1])

    /// The v1 Open Chords track (design §7, Phase 1).
    static let openChords: [ChordShape] = [.em, .am, .e, .a, .d, .g, .c, .dm, .f]
}
