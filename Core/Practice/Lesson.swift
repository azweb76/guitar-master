import Foundation

/// A track is a path through the curriculum (design §3: Meet Your Guitar → First Notes → Open Chords
/// → Strumming → Songs → Scales).
struct Track: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    var subtitle: String
    var symbol: String
    var units: [Unit]

    var lessons: [Lesson] { units.flatMap(\.lessons) }
}

struct Unit: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    var lessons: [Lesson]
}

struct Lesson: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    var summary: String
    var steps: [LessonStep]
    /// Minutes, roughly, for the Today card.
    var minutes: Int = 3
    /// Games: seconds to clear as many steps as possible.
    var timeLimit: Double? = nil

    var isGame: Bool { timeLimit != nil }
}

/// One thing the lesson asks for. Untimed steps wait for you; timed steps run against the metronome.
enum LessonStep: Codable, Hashable, Sendable {
    /// Read, look, then tap Continue (beginner experiences).
    case info(title: String, body: String, symbol: String)
    /// Pluck anything (first sound, mic check).
    case pluckAny(prompt: String)
    /// Play this pitch anywhere on the neck; `position` is where the diagram shows it.
    case note(midi: Int, position: FretPosition?, prompt: String?)
    /// Strum this chord once and let it ring.
    case chord(name: String, prompt: String?)
    /// Play these notes in time.
    case melody(title: String, notes: [MelodyNote], bpm: Double)
    /// Strum each chord on its beats, changing on time.
    case chordChanges(chords: [String], beatsPerChord: Int, bars: Int, bpm: Double)
    /// Strum a rhythm pattern over a progression (onsets graded on an eighth-note grid).
    case strumming(pattern: StrumPattern, chords: [String], bpm: Double)
    /// Tune each string with the tuner, within `toleranceCents`.
    case tuneUp(toleranceCents: Double)

    var isTimed: Bool {
        switch self {
        case .melody, .chordChanges, .strumming: true
        default: false
        }
    }

    var needsChords: Bool {
        switch self {
        case .chord, .chordChanges, .strumming: true
        default: false
        }
    }
}

struct MelodyNote: Codable, Hashable, Sendable {
    var midi: Int
    /// Start, in beats from the first note.
    var beat: Double
    var position: FretPosition?
}

/// Eight eighth-note slots per bar: D = down, U = up, nil = miss (rest).
struct StrumPattern: Codable, Hashable, Sendable {
    enum Stroke: String, Codable, Sendable { case down = "D", up = "U" }
    var name: String
    var slots: [Stroke?]

    /// "D D U U D U" style label.
    var label: String { slots.compactMap { $0?.rawValue }.joined(separator: " ") }

    static let quarters = StrumPattern(name: "Down on the beat", slots: [.down, nil, .down, nil, .down, nil, .down, nil])
    static let eighths = StrumPattern(name: "Down-up eighths", slots: [.down, .up, .down, .up, .down, .up, .down, .up])
    static let folk = StrumPattern(name: "Folk strum", slots: [.down, nil, .down, .up, nil, .up, .down, .up])
}

extension ChordShape {
    static func named(_ name: String) -> ChordShape? {
        (openChords + extraChords).first { $0.name == name }
    }

    /// Shapes outside the v1 open set (used by songs and later phases).
    static let extraChords: [ChordShape] = [
        ChordShape(name: "E7", frets: [0, 2, 0, 1, 0, 0]),
        ChordShape(name: "A7", frets: [nil, 0, 2, 0, 2, 0]),
        ChordShape(name: "D7", frets: [nil, nil, 0, 2, 1, 2]),
        ChordShape(name: "G7", frets: [3, 2, 0, 0, 0, 1]),
        ChordShape(name: "C7", frets: [nil, 3, 2, 3, 1, 0]),
        ChordShape(name: "B7", frets: [nil, 2, 1, 2, 0, 2]),
        ChordShape(name: "Em7", frets: [0, 2, 0, 0, 0, 0]),
        ChordShape(name: "Cadd9", frets: [nil, 3, 2, 0, 3, 0]),
        ChordShape(name: "Bm", frets: [nil, 2, 4, 4, 3, 2]),
    ]
}
