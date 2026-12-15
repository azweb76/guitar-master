import Foundation

/// Adaptive placement benchmark (design §3.2): starts super simple, climbs until you can't pass a
/// level (after one retry), and places you in the track before it. Never "failed".
enum Placement {
    struct Level: Identifiable, Hashable, Sendable {
        var id: Int
        var title: String
        var instruction: String
        var lesson: Lesson
        var pitchGate: Double
        var timingGate: Double?
        /// Where you start if you can't pass this level yet: (track, lesson).
        var placesAt: String
        var placementTitle: String
    }

    static let levels: [Level] = [
        Level(id: 0, title: "Pluck any string", instruction: "Any string, any way.",
              lesson: Lesson(id: "probe-0", title: "Level 0", summary: "", steps: [.pluckAny(prompt: "Pluck any string")]),
              pitchGate: 0.5, timingGate: nil, placesAt: "meet-hello", placementTitle: "Meet Your Guitar"),
        Level(id: 1, title: "Open strings", instruction: "Play each string when it's named.",
              lesson: Lesson(id: "probe-1", title: "Level 1", summary: "", steps: [
                  Curriculum.note("E2", string: 0, fret: 0, prompt: "Low E string"), Curriculum.note("A2", string: 1, fret: 0, prompt: "A string"),
                  Curriculum.note("D3", string: 2, fret: 0, prompt: "D string"), Curriculum.note("G3", string: 3, fret: 0, prompt: "G string"),
                  Curriculum.note("B3", string: 4, fret: 0, prompt: "B string"), Curriculum.note("E4", string: 5, fret: 0, prompt: "High E string"),
              ]),
              pitchGate: 0.8, timingGate: nil, placesAt: "meet-hello", placementTitle: "Meet Your Guitar"),
        Level(id: 2, title: "Fretted notes", instruction: "Frets 1 and 3 on the top two strings.",
              lesson: Lesson(id: "probe-2", title: "Level 2", summary: "", steps: [
                  Curriculum.note("F4", string: 5, fret: 1), Curriculum.note("G4", string: 5, fret: 3),
                  Curriculum.note("C4", string: 4, fret: 1), Curriculum.note("D4", string: 4, fret: 3),
              ]),
              pitchGate: 0.8, timingGate: nil, placesAt: "notes-open", placementTitle: "First Notes"),
        Level(id: 3, title: "A short melody", instruction: "Ode to Joy, in time with the click.",
              lesson: Lesson(id: "probe-3", title: "Level 3", summary: "", steps: [
                  Curriculum.melody("Ode to Joy", bpm: 60, [
                      ("E4", 5, 0, 1), ("E4", 5, 0, 1), ("F4", 5, 1, 1), ("G4", 5, 3, 1),
                      ("G4", 5, 3, 1), ("F4", 5, 1, 1), ("E4", 5, 0, 1), ("D4", 4, 3, 1),
                  ]),
              ]),
              pitchGate: 0.8, timingGate: 0.5, placesAt: "notes-e-string", placementTitle: "First Notes, top strings"),
        Level(id: 4, title: "First chords", instruction: "Hold Em, strum once. Then Am.",
              lesson: Lesson(id: "probe-4", title: "Level 4", summary: "", steps: [
                  .chord(name: "Em", prompt: "Strum Em and let it ring"), .chord(name: "Am", prompt: "Now Am"),
              ]),
              pitchGate: 0.8, timingGate: nil, placesAt: "notes-ode", placementTitle: "First Notes, melodies"),
        Level(id: 5, title: "Chord changes", instruction: "G, C, D, G — one strum per beat.",
              lesson: Lesson(id: "probe-5", title: "Level 5", summary: "", steps: [
                  .chordChanges(chords: ["G", "C", "D", "G"], beatsPerChord: 2, bars: 2, bpm: 60),
              ]),
              pitchGate: 0.75, timingGate: 0.5, placesAt: "chord-em", placementTitle: "Open Chords"),
        Level(id: 6, title: "Strumming", instruction: "D D U U D U over Em, C, G, D.",
              lesson: Lesson(id: "probe-6", title: "Level 6", summary: "", steps: [
                  .strumming(pattern: .folk, chords: ["Em", "C"], bpm: 80),
              ]),
              pitchGate: 0.75, timingGate: 0.6, placesAt: "strum-quarters-em", placementTitle: "Strumming"),
        Level(id: 7, title: "Barre chord", instruction: "An F chord, every string clean.",
              lesson: Lesson(id: "probe-7", title: "Level 7", summary: "", steps: [
                  .chord(name: "F", prompt: "Strum F and let it ring"), .chord(name: "F", prompt: "Once more"),
              ]),
              pitchGate: 0.5, timingGate: nil, placesAt: "strum-folk", placementTitle: "Strumming, folk patterns"),
    ]

    /// Passing everything places you here.
    static let topPlacement = (lesson: "songs-amazing-grace", title: "Songs")

    static func passed(_ result: LessonResult, level: Level) -> Bool {
        result.pitchAccuracy >= level.pitchGate && (level.timingGate.map { (result.timingScore ?? 0) >= $0 } ?? true)
    }

    /// The adaptive run.
    struct Run: Codable, Hashable, Sendable {
        enum Mode: String, Codable, Sendable { case climbing, descending }
        var mode: Mode = .climbing
        var level = 0
        var retried = false
        var results: [Int: Double] = [:]
        /// Set when the benchmark is over.
        var placement: Placement.Outcome?

        /// "I already play": start at Level 4 and step down on failure.
        static var experienced: Run { Run(mode: .descending, level: 4) }

        mutating func record(passed: Bool, score: Double) {
            results[level] = score
            switch (mode, passed) {
            case (.climbing, true):
                if level + 1 < Placement.levels.count { level += 1; retried = false } else { placement = .top }
            case (.climbing, false):
                if !retried { retried = true } else { placement = .level(level) }
            case (.descending, true):
                // Passed after stepping down: switch to climbing from the next level.
                mode = .climbing
                retried = false
                if level + 1 < Placement.levels.count { level += 1 } else { placement = .top }
            case (.descending, false):
                if level == 0 { placement = .level(0) } else { level -= 1 }
            }
        }

        /// "I haven't learned this yet": place right here, no attempt recorded.
        mutating func notYet() { placement = .level(level) }
    }

    enum Outcome: Codable, Hashable, Sendable {
        /// Couldn't pass this level yet: start at its placement.
        case level(Int)
        case top

        var lessonID: String {
            switch self {
            case .level(let l): Placement.levels[l].placesAt
            case .top: Placement.topPlacement.lesson
            }
        }

        var title: String {
            switch self {
            case .level(let l): Placement.levels[l].placementTitle
            case .top: Placement.topPlacement.title
            }
        }

        /// Encouraging, never "failed" (design §3.2).
        var message: String {
            switch self {
            case .level(0), .level(1): "Let's start at the very beginning: Meet Your Guitar."
            case .level(let l) where l <= 4: "You're ready for \(title)."
            case .level: "You're ready for \(title)."
            case .top: "You can already play. Songs and scales are next."
            }
        }

        /// Highest level passed (−1 for none), for "can only raise" retake rules.
        var rank: Int {
            switch self {
            case .level(let l): l
            case .top: Placement.levels.count
            }
        }
    }
}
