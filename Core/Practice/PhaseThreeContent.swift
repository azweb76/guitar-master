import Foundation

/// Phase 3 content: the Scales track.
enum PhaseThreeContent {
    static var tracks: [Track] { [scales] }

    /// A scale run from (string, fret) pairs in standard tuning; one beat each.
    static func run(_ title: String, bpm: Double, _ frets: [(Int, Int)], downToo: Bool = false) -> LessonStep {
        let path = downToo ? frets + frets.dropLast().reversed() : frets
        let notes = path.enumerated().map { i, sf in
            MelodyNote(midi: Tuning.standard.strings[sf.0] + sf.1, beat: Double(i), position: FretPosition(string: sf.0, fret: sf.1))
        }
        return .melody(title: title, notes: notes, bpm: bpm)
    }

    static let cMajor = [(1, 3), (2, 0), (2, 2), (2, 3), (3, 0), (3, 2), (4, 0), (4, 1)]
    static let gMajor = [(0, 3), (1, 0), (1, 2), (1, 3), (2, 0), (2, 2), (2, 4), (3, 0)]
    static let eMinorPent = [(0, 0), (0, 3), (1, 0), (1, 2), (2, 0), (2, 2), (3, 0), (3, 2), (4, 0), (4, 3), (5, 0), (5, 3)]
    static let aMinorPent = [(0, 5), (0, 8), (1, 5), (1, 7), (2, 5), (2, 7), (3, 5), (3, 7), (4, 5), (4, 8), (5, 5), (5, 8)]

    static let scales = Track(
        id: "scales", title: "Scales", subtitle: "Finger strength, the fretboard, and the start of soloing.", symbol: "stairs",
        units: [
            Unit(id: "scales-1", title: "Major scales", lessons: [
                Lesson(id: "scales-c-major", title: "C major", summary: "Do re mi, in open position.", steps: [
                    .info(title: "C major", body: "Eight notes, C to C. One finger per fret: index on 1, middle on 2, ring on 3.", symbol: "stairs"),
                    run("C major, up", bpm: 60, cMajor),
                    run("C major, up and down", bpm: 70, cMajor, downToo: true),
                ], minutes: 3),
                Lesson(id: "scales-g-major", title: "G major", summary: "Starts on the low E string.", steps: [
                    run("G major, up", bpm: 60, gMajor),
                    run("G major, up and down", bpm: 70, gMajor, downToo: true),
                ], minutes: 3),
            ]),
            Unit(id: "scales-2", title: "Pentatonic", lessons: [
                Lesson(id: "scales-e-minor-pent", title: "E minor pentatonic", summary: "Open strings and 2nd/3rd frets.", steps: [
                    .info(title: "Pentatonic", body: "Five notes per octave and no wrong-sounding ones: the scale most rock, blues and folk solos use.", symbol: "music.note"),
                    run("E minor pentatonic, up", bpm: 70, eMinorPent),
                    run("E minor pentatonic, up and down", bpm: 80, eMinorPent, downToo: true),
                ], minutes: 3),
                Lesson(id: "scales-a-minor-pent", title: "A minor pentatonic, box 1", summary: "The famous shape at the 5th fret.", steps: [
                    .info(title: "Box 1", body: "Index finger on the 5th fret, ring or pinky on the 7th and 8th. The same box works anywhere on the neck.", symbol: "square.grid.3x3"),
                    run("A minor pentatonic, up", bpm: 70, aMinorPent),
                    run("A minor pentatonic, up and down", bpm: 80, aMinorPent, downToo: true),
                ], minutes: 4),
            ]),
        ])
}

extension Lesson {
    /// The lesson as written for standard tuning, re-placed on this guitar's tuning and capo:
    /// target notes stay the same pitch, positions move to where that pitch is on this guitar
    /// (the same string when possible).
    func adapted(to guitar: Guitar) -> Lesson {
        guard guitar.tuning.strings != Tuning.standard.strings || guitar.capo != 0 else { return self }
        // A whole-guitar shift (half-step down) reads like a capo: same frets, everything sounds shifted.
        if let shift = guitar.tuning.uniformShift, shift != 0, guitar.capo == 0 {
            var copy = self
            copy.steps = steps.map { step in
                switch step {
                case .note(let midi, let position, let prompt): return .note(midi: midi + shift, position: position, prompt: prompt)
                case .melody(let title, let notes, let bpm):
                    return .melody(title: title, notes: notes.map { MelodyNote(midi: $0.midi + shift, beat: $0.beat, position: $0.position) }, bpm: bpm)
                default: return step
                }
            }
            return copy
        }
        func place(_ midi: Int, _ original: FretPosition?) -> FretPosition? {
            let options = Fretboard.positions(of: midi, on: guitar, maxFret: 12)
            guard let original else { return nil }
            return options.min { a, b in
                (a.string == original.string ? 0 : 1, abs(a.fret - original.fret)) < (b.string == original.string ? 0 : 1, abs(b.fret - original.fret))
            }
        }
        var copy = self
        copy.steps = steps.map { step in
            switch step {
            case .note(let midi, let position, let prompt):
                return .note(midi: midi, position: place(midi, position), prompt: prompt)
            case .melody(let title, let notes, let bpm):
                return .melody(title: title, notes: notes.map { MelodyNote(midi: $0.midi, beat: $0.beat, position: place($0.midi, $0.position)) }, bpm: bpm)
            default:
                return step
            }
        }
        return copy
    }
}
