import Foundation

/// v1 content (design §3.1, §7). All tunes are public domain; exercises are our own.
enum Curriculum {
    static let tracks: [Track] = [meetYourGuitar, firstNotes, openChords, strumming]

    static func track(id: String) -> Track? { allTracks.first { $0.id == id } }

    static func lesson(id: String) -> Lesson? { allTracks.lazy.flatMap(\.lessons).first { $0.id == id } }

    static func track(containing lessonID: String) -> Track? {
        allTracks.first { $0.lessons.contains { $0.id == lessonID } }
    }

    /// v1 tracks plus later-phase tracks (songs, scales).
    static let allTracks: [Track] = tracks + ExtraContent.tracks

    /// All lessons in order (used for "next lesson").
    static var orderedLessons: [Lesson] { allTracks.flatMap(\.lessons) }

    // MARK: Helpers

    static func note(_ name: String, string: Int, fret: Int, prompt: String? = nil) -> LessonStep {
        .note(midi: Pitch.parse(name)!, position: FretPosition(string: string, fret: fret), prompt: prompt)
    }

    /// Melody from (note, string, fret, beats) — `beats` is the note's length; starts accumulate.
    static func melody(_ title: String, bpm: Double, _ notes: [(String, Int, Int, Double)]) -> LessonStep {
        var beat = 0.0
        let melodyNotes = notes.map { name, string, fret, length -> MelodyNote in
            defer { beat += length }
            return MelodyNote(midi: Pitch.parse(name)!, beat: beat, position: FretPosition(string: string, fret: fret))
        }
        return .melody(title: title, notes: melodyNotes, bpm: bpm)
    }

    // MARK: Meet Your Guitar (absolute beginners, design §3.1)

    static let meetYourGuitar = Track(
        id: "meet", title: "Meet Your Guitar", subtitle: "Never held a guitar? Start here.", symbol: "hand.wave",
        units: [Unit(id: "meet-1", title: "First steps", lessons: [
            Lesson(id: "meet-hello", title: "Hello, guitar", summary: "Make your first sound.", steps: [
                .info(title: "Let's hear it", body: "Hold the guitar any way that's comfortable and pluck any string with your thumb.", symbol: "hand.point.up.left"),
                .pluckAny(prompt: "Pluck any string"),
                .info(title: "That's your first sound", body: "Guitar Master heard it. Every lesson works like this: you play, the app listens.", symbol: "checkmark.circle"),
            ], minutes: 1),
            Lesson(id: "meet-parts", title: "Parts of the guitar", summary: "Headstock, neck, frets, soundhole, bridge.", steps: [
                .info(title: "Headstock and tuning pegs", body: "At the far end. Turning a peg tightens or loosens a string, which raises or lowers its note.", symbol: "dial.medium"),
                .info(title: "Neck and frets", body: "The long part you hold. The metal strips across it are frets. Pressing a string just behind a fret changes its note.", symbol: "line.3.horizontal"),
                .info(title: "Soundhole and bridge", body: "Strum over the soundhole. The strings are tied off at the bridge, below it.", symbol: "circle.circle"),
            ], minutes: 1),
            Lesson(id: "meet-hold", title: "How to hold it", summary: "Sit comfortably, guitar on your leg.", steps: [
                .info(title: "Sit up", body: "Sit on a chair without arms. Rest the guitar's waist on your right leg (left leg if you play left-handed).", symbol: "figure.seated.side.air.upper"),
                .info(title: "Let it lean back a little", body: "The soundhole faces forward, the neck points slightly up. Your strumming arm rests on top of the body.", symbol: "arrow.up.right"),
                .info(title: "Relax your hands", body: "The hand on the neck curls like you're holding a ball. Thumb behind the neck, not wrapped over.", symbol: "hand.raised"),
            ], minutes: 1),
            Lesson(id: "meet-thick-thin", title: "Thick to thin", summary: "Which string is which.", steps: [
                .info(title: "Six strings", body: "The thickest string is closest to your face; it sounds lowest. The thinnest is closest to the floor.", symbol: "line.3.horizontal.decrease"),
                .note(midi: 40, position: FretPosition(string: 0, fret: 0), prompt: "Pluck the thickest string"),
                .note(midi: 64, position: FretPosition(string: 5, fret: 0), prompt: "Now the thinnest"),
            ], minutes: 2),
            Lesson(id: "meet-names", title: "String names", summary: "E A D G B E.", steps: [
                .info(title: "E A D G B E", body: "Thick to thin: Eddie Ate Dynamite, Good Bye Eddie. Guitarists also number them 6 (thick) to 1 (thin).", symbol: "textformat.abc"),
                note("E2", string: 0, fret: 0, prompt: "Play the low E string"),
                note("A2", string: 1, fret: 0, prompt: "Play the A string"),
                note("D3", string: 2, fret: 0, prompt: "Play the D string"),
                note("G3", string: 3, fret: 0, prompt: "Play the G string"),
                note("B3", string: 4, fret: 0, prompt: "Play the B string"),
                note("E4", string: 5, fret: 0, prompt: "Play the high E string"),
            ], minutes: 2),
            Lesson(id: "meet-pick", title: "Pick or fingers", summary: "Try both.", steps: [
                .info(title: "Thumb or pick", body: "Beginners often use the thumb: soft and warm. A pick is louder and brighter. Hold it between thumb and the side of your first finger, just the tip showing.", symbol: "hand.point.right"),
                note("G3", string: 3, fret: 0, prompt: "Pluck the G string"),
                note("G3", string: 3, fret: 0, prompt: "Again, a little softer"),
                note("G3", string: 3, fret: 0, prompt: "Again, a little louder"),
                note("G3", string: 3, fret: 0, prompt: "One more, nice and even"),
            ], minutes: 2),
            Lesson(id: "meet-tune", title: "Tune up", summary: "Every string in tune.", steps: [
                .info(title: "Why tune", body: "Strings drift. A tuned guitar sounds right and lets the app hear you accurately. Play a string; if it's flat, tighten the peg a little; if sharp, loosen it.", symbol: "tuningfork"),
                .tuneUp(toleranceCents: 10),
            ], minutes: 3),
            Lesson(id: "meet-first-fret", title: "Your first fret", summary: "Press, then pluck.", steps: [
                .info(title: "Press just behind the fret", body: "Use your fingertip, close to the fret wire, firm enough that the note rings instead of buzzing.", symbol: "hand.point.up"),
                note("G4", string: 5, fret: 3, prompt: "High E string, 3rd fret: G"),
                note("G4", string: 5, fret: 3, prompt: "Again — let it ring"),
            ], minutes: 2),
            Lesson(id: "meet-first-song", title: "Your first song", summary: "Four notes on one string.", steps: [
                melody("Hot Cross Buns", bpm: 60, [
                    ("B3", 4, 0, 1), ("A3", 3, 2, 1), ("G3", 3, 0, 2),
                    ("B3", 4, 0, 1), ("A3", 3, 2, 1), ("G3", 3, 0, 2),
                ]),
                .info(title: "You played a song", body: "That's Meet Your Guitar done. Next up: First Notes.", symbol: "music.note"),
            ], minutes: 2),
        ])])

    // MARK: First Notes

    static let firstNotes = Track(
        id: "notes", title: "First Notes", subtitle: "Single notes, open strings to the 5th fret.", symbol: "music.note",
        units: [
            Unit(id: "notes-1", title: "Open strings", lessons: [
                Lesson(id: "notes-open", title: "All six open strings", summary: "E A D G B E, any order.", steps: [
                    note("E2", string: 0, fret: 0), note("A2", string: 1, fret: 0), note("D3", string: 2, fret: 0),
                    note("G3", string: 3, fret: 0), note("B3", string: 4, fret: 0), note("E4", string: 5, fret: 0),
                    note("G3", string: 3, fret: 0), note("A2", string: 1, fret: 0), note("E4", string: 5, fret: 0), note("D3", string: 2, fret: 0),
                ]),
            ]),
            Unit(id: "notes-2", title: "Top two strings", lessons: [
                Lesson(id: "notes-e-string", title: "E, F, G on the 1st string", summary: "Open, 1st fret, 3rd fret.", steps: [
                    note("E4", string: 5, fret: 0), note("F4", string: 5, fret: 1), note("G4", string: 5, fret: 3),
                    note("F4", string: 5, fret: 1), note("E4", string: 5, fret: 0), note("G4", string: 5, fret: 3),
                ]),
                Lesson(id: "notes-b-string", title: "B, C, D on the 2nd string", summary: "Open, 1st fret, 3rd fret.", steps: [
                    note("B3", string: 4, fret: 0), note("C4", string: 4, fret: 1), note("D4", string: 4, fret: 3),
                    note("C4", string: 4, fret: 1), note("B3", string: 4, fret: 0), note("D4", string: 4, fret: 3),
                ]),
                Lesson(id: "notes-top-mix", title: "B to G", summary: "Six notes across two strings.", steps: [
                    note("B3", string: 4, fret: 0), note("C4", string: 4, fret: 1), note("D4", string: 4, fret: 3),
                    note("E4", string: 5, fret: 0), note("F4", string: 5, fret: 1), note("G4", string: 5, fret: 3),
                    note("F4", string: 5, fret: 1), note("E4", string: 5, fret: 0), note("D4", string: 4, fret: 3), note("C4", string: 4, fret: 1),
                ]),
            ]),
            Unit(id: "notes-3", title: "Melodies", lessons: [
                Lesson(id: "notes-ode", title: "Ode to Joy", summary: "Beethoven, top two strings.", steps: [
                    melody("Ode to Joy", bpm: 70, [
                        ("E4", 5, 0, 1), ("E4", 5, 0, 1), ("F4", 5, 1, 1), ("G4", 5, 3, 1),
                        ("G4", 5, 3, 1), ("F4", 5, 1, 1), ("E4", 5, 0, 1), ("D4", 4, 3, 1),
                        ("C4", 4, 1, 1), ("C4", 4, 1, 1), ("D4", 4, 3, 1), ("E4", 5, 0, 1),
                        ("E4", 5, 0, 1.5), ("D4", 4, 3, 0.5), ("D4", 4, 3, 2),
                    ]),
                ]),
                Lesson(id: "notes-mary", title: "Mary Had a Little Lamb", summary: "Three notes, one tune.", steps: [
                    melody("Mary Had a Little Lamb", bpm: 80, [
                        ("E4", 5, 0, 1), ("D4", 4, 3, 1), ("C4", 4, 1, 1), ("D4", 4, 3, 1),
                        ("E4", 5, 0, 1), ("E4", 5, 0, 1), ("E4", 5, 0, 2),
                        ("D4", 4, 3, 1), ("D4", 4, 3, 1), ("D4", 4, 3, 2),
                        ("E4", 5, 0, 1), ("G4", 5, 3, 1), ("G4", 5, 3, 2),
                    ]),
                ]),
                Lesson(id: "notes-twinkle", title: "Twinkle, Twinkle", summary: "G, D and E strings.", steps: [
                    melody("Twinkle, Twinkle, Little Star", bpm: 80, [
                        ("C4", 4, 1, 1), ("C4", 4, 1, 1), ("G4", 5, 3, 1), ("G4", 5, 3, 1),
                        ("A4", 5, 5, 1), ("A4", 5, 5, 1), ("G4", 5, 3, 2),
                        ("F4", 5, 1, 1), ("F4", 5, 1, 1), ("E4", 5, 0, 1), ("E4", 5, 0, 1),
                        ("D4", 4, 3, 1), ("D4", 4, 3, 1), ("C4", 4, 1, 2),
                    ]),
                ]),
            ]),
            Unit(id: "notes-4", title: "Middle and low strings", lessons: [
                Lesson(id: "notes-g-d", title: "G and D strings", summary: "A, E and F.", steps: [
                    note("G3", string: 3, fret: 0), note("A3", string: 3, fret: 2), note("D3", string: 2, fret: 0),
                    note("E3", string: 2, fret: 2), note("F3", string: 2, fret: 3), note("A3", string: 3, fret: 2),
                ]),
                Lesson(id: "notes-low", title: "Low E and A strings", summary: "E F G, A B C.", steps: [
                    note("E2", string: 0, fret: 0), note("F2", string: 0, fret: 1), note("G2", string: 0, fret: 3),
                    note("A2", string: 1, fret: 0), note("B2", string: 1, fret: 2), note("C3", string: 1, fret: 3),
                ]),
                Lesson(id: "notes-c-scale", title: "C major scale", summary: "C to C, one octave.", steps: [
                    melody("C major scale", bpm: 70, [
                        ("C3", 1, 3, 1), ("D3", 2, 0, 1), ("E3", 2, 2, 1), ("F3", 2, 3, 1),
                        ("G3", 3, 0, 1), ("A3", 3, 2, 1), ("B3", 4, 0, 1), ("C4", 4, 1, 2),
                    ]),
                ]),
            ]),
        ])

    // MARK: Open Chords

    static func chordLesson(_ name: String, _ summary: String) -> Lesson {
        Lesson(id: "chord-\(name.lowercased())", title: "\(name) chord", summary: summary, steps: [
            .chord(name: name, prompt: "Place your fingers, then strum and let it ring"),
            .chord(name: name, prompt: "Lift off, then place it again"),
            .chord(name: name, prompt: "Once more"),
            .chord(name: name, prompt: "Last time — every string ringing"),
        ])
    }

    static func changeLesson(_ chords: [String], bpm: Double, beats: Int = 4, bars: Int = 4) -> Lesson {
        Lesson(id: "change-" + chords.map { $0.lowercased() }.joined(separator: "-"),
               title: chords.joined(separator: " → "), summary: "One strum per beat, change on time.",
               steps: [.chordChanges(chords: chords, beatsPerChord: beats, bars: bars, bpm: bpm)])
    }

    static let openChords = Track(
        id: "chords", title: "Open Chords", subtitle: "The nine chords behind most songs.", symbol: "guitars",
        units: [
            Unit(id: "chords-1", title: "First chords", lessons: [
                chordLesson("Em", "Two fingers, all six strings."),
                chordLesson("Am", "Skip the low E string."),
                chordLesson("E", "Em plus one finger."),
                chordLesson("A", "Three fingers in a row."),
            ]),
            Unit(id: "chords-2", title: "First changes", lessons: [
                changeLesson(["Em", "Am"], bpm: 50),
                changeLesson(["Am", "E"], bpm: 50),
                changeLesson(["E", "A"], bpm: 50),
            ]),
            Unit(id: "chords-3", title: "D, G and C", lessons: [
                chordLesson("D", "Top four strings only."),
                chordLesson("G", "Low and high strings fretted."),
                chordLesson("C", "Skip the low E string."),
                changeLesson(["G", "C"], bpm: 50),
                changeLesson(["C", "D"], bpm: 50),
                changeLesson(["G", "C", "D", "G"], bpm: 60, beats: 4, bars: 4),
            ]),
            Unit(id: "chords-4", title: "Dm and F", lessons: [
                chordLesson("Dm", "D with one finger moved."),
                changeLesson(["Am", "Dm", "E", "Am"], bpm: 60),
                chordLesson("F", "Your first barre: take it slowly."),
                changeLesson(["C", "F"], bpm: 50),
            ]),
        ])

    // MARK: Strumming

    static let strumming = Track(
        id: "strum", title: "Strumming", subtitle: "Rhythm patterns over chord progressions.", symbol: "metronome",
        units: [
            Unit(id: "strum-1", title: "Steady beat", lessons: [
                Lesson(id: "strum-quarters-em", title: "Down on the beat", summary: "Em, four strums a bar.",
                       steps: [.strumming(pattern: .quarters, chords: ["Em", "Em"], bpm: 70)]),
                Lesson(id: "strum-quarters-prog", title: "Beat and change", summary: "G C D G, four strums each.",
                       steps: [.strumming(pattern: .quarters, chords: ["G", "C", "D", "G"], bpm: 70)]),
            ]),
            Unit(id: "strum-2", title: "Eighths", lessons: [
                Lesson(id: "strum-eighths", title: "Down-up", summary: "Eight strums a bar on Em.",
                       steps: [.strumming(pattern: .eighths, chords: ["Em", "Em"], bpm: 60)]),
                Lesson(id: "strum-folk", title: "D D U U D U", summary: "The strum behind a thousand songs.",
                       steps: [.strumming(pattern: .folk, chords: ["Em", "Em"], bpm: 60)]),
                Lesson(id: "strum-folk-prog", title: "Folk strum: Em C G D", summary: "One bar each.",
                       steps: [.strumming(pattern: .folk, chords: ["Em", "C", "G", "D"], bpm: 70)]),
            ]),
        ])
}
