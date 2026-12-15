import Foundation

/// Tracks beyond the v1 four (Songs; Scales arrive in Phase 3). Every tune here is public domain
/// (traditional or published before 1929); arrangements are our own.
enum ExtraContent {
    static var tracks: [Track] { [songs] + PhaseThreeContent.tracks }

    private static func about(_ title: String, _ body: String) -> LessonStep {
        .info(title: title, body: body, symbol: "music.mic")
    }

    static let songs = Track(
        id: "songs", title: "Songs", subtitle: "Public-domain songs: chords, strumming and melody.", symbol: "music.mic",
        units: [
            Unit(id: "songs-1", title: "Two and three chords", lessons: [
                Lesson(id: "songs-down-in-the-valley", title: "Down in the Valley", summary: "G and D, waltz time.", steps: [
                    about("Down in the Valley", "An American folk song in 3/4: count 1-2-3, strum on each beat. Just G and D."),
                    .chordChanges(chords: ["G", "G", "G", "D", "D", "D", "D", "G"], beatsPerChord: 3, bars: 6, bpm: 90),
                ], minutes: 2),
                Lesson(id: "songs-amazing-grace", title: "Amazing Grace", summary: "G, C and D in 3/4.", steps: [
                    about("Amazing Grace", "A hymn from 1779. Three beats to each chord box — one strum per beat."),
                    .chordChanges(chords: ["G", "G", "C", "G", "G", "G", "D", "D", "G", "G", "C", "G", "G", "D", "G", "G"],
                                  beatsPerChord: 3, bars: 12, bpm: 80),
                ], minutes: 3),
                Lesson(id: "songs-oh-susanna", title: "Oh! Susanna", summary: "G and D, folk strum.", steps: [
                    about("Oh! Susanna", "Stephen Foster, 1848. One bar per chord with the D D U U D U strum."),
                    .strumming(pattern: .folk, chords: ["G", "G", "G", "D"], bpm: 80),
                ], minutes: 2),
            ]),
            Unit(id: "songs-2", title: "Melody and chords", lessons: [
                Lesson(id: "songs-saints-melody", title: "When the Saints: melody", summary: "Top two strings.", steps: [
                    about("When the Saints Go Marching In", "A traditional spiritual. First the tune, then the chords."),
                    Curriculum.melody("When the Saints", bpm: 100, [
                        ("C4", 4, 1, 1), ("E4", 5, 0, 1), ("F4", 5, 1, 1), ("G4", 5, 3, 4),
                        ("C4", 4, 1, 1), ("E4", 5, 0, 1), ("F4", 5, 1, 1), ("G4", 5, 3, 4),
                        ("C4", 4, 1, 1), ("E4", 5, 0, 1), ("F4", 5, 1, 1), ("G4", 5, 3, 2),
                        ("E4", 5, 0, 2), ("C4", 4, 1, 2), ("E4", 5, 0, 2), ("D4", 4, 3, 4),
                    ]),
                ], minutes: 2),
                Lesson(id: "songs-saints-chords", title: "When the Saints: chords", summary: "C, F and G.", steps: [
                    .chordChanges(chords: ["C", "C", "C", "G", "C", "F", "G", "C"], beatsPerChord: 4, bars: 8, bpm: 90),
                ], minutes: 2),
            ]),
            Unit(id: "songs-3", title: "Minor keys", lessons: [
                Lesson(id: "songs-rising-sun", title: "House of the Rising Sun", summary: "Am C D F E, 6/8 feel.", steps: [
                    about("House of the Rising Sun", "A traditional American ballad. Count 1-2-3 per chord; the E sets up the return to Am."),
                    .chordChanges(chords: ["Am", "C", "D", "F", "Am", "C", "E", "E", "Am", "C", "D", "F", "Am", "E", "Am", "E"],
                                  beatsPerChord: 3, bars: 12, bpm: 90),
                ], minutes: 3),
                Lesson(id: "songs-greensleeves", title: "Greensleeves", summary: "Am G F E in 3/4.", steps: [
                    about("Greensleeves", "An English tune from the 1500s."),
                    .chordChanges(chords: ["Am", "G", "F", "E", "Am", "G", "E", "Am"], beatsPerChord: 3, bars: 6, bpm: 80),
                ], minutes: 2),
            ]),
        ])
}

/// Timed games (design §2: note finder, chord-change speed run). Ordinary lessons with a time limit:
/// the score is how many steps you clear before time runs out.
enum Games {
    static let noteFinderID = "game-note-finder"
    static func speedRunID(_ a: String, _ b: String) -> String { "game-speed-\(a.lowercased())-\(b.lowercased())" }

    /// Natural notes on frets 0–5: shown by name only — find them anywhere on the neck.
    static func noteFinder(guitar: Guitar, seed: UInt64 = UInt64(Date().timeIntervalSince1970)) -> Lesson {
        var rng = SeededRandom(seed: seed)
        let pool = Set(guitar.tuning.strings.flatMap { s in (0...5).map { s + guitar.capo + $0 } })
            .filter { [0, 2, 4, 5, 7, 9, 11].contains(Pitch.pitchClass($0)) }
            .sorted()
        var steps: [LessonStep] = []
        var last: Int?
        while steps.count < 80 {
            let midi = pool[Int(rng.next() % UInt64(pool.count))]
            guard midi != last else { continue }
            last = midi
            steps.append(.note(midi: midi, position: nil, prompt: "Find it anywhere"))
        }
        var lesson = Lesson(id: noteFinderID, title: "Note finder", summary: "How many notes in a minute?", steps: steps, minutes: 1)
        lesson.timeLimit = 60
        return lesson
    }

    /// Switch between two chords as fast as you can, one clean strum each.
    static func speedRun(_ a: String, _ b: String) -> Lesson {
        let steps = (0..<80).map { i -> LessonStep in .chord(name: i % 2 == 0 ? a : b, prompt: nil) }
        var lesson = Lesson(id: speedRunID(a, b), title: "\(a) ↔ \(b) speed run", summary: "Clean changes in a minute.", steps: steps, minutes: 1)
        lesson.timeLimit = 60
        return lesson
    }

    static let speedRunPairs: [(String, String)] = [("Em", "Am"), ("G", "C"), ("C", "D"), ("D", "A"), ("Am", "F")]
}

/// Today's session (design §2 journey 4): warm-up → next lesson → worst trouble spot → a song.
enum DailySession {
    static func build(data: PracticeData, guitar: Guitar, date: Date = Date()) -> Lesson {
        var steps: [LessonStep] = []
        steps.append(.info(title: "Warm up", body: "Tune up first, then let's play.", symbol: "flame"))
        steps.append(.tuneUp(toleranceCents: 10))
        if let next = data.nextLesson {
            steps.append(.info(title: next.title, body: next.summary, symbol: "book"))
            steps += next.steps.filter { if case .info = $0 { false } else { true } }
        }
        let spots = TroubleSpots.spots(from: data.sessions, now: date, limit: 2)
        if let drill = TroubleSpots.drill(for: spots, guitar: guitar) {
            steps.append(.info(title: "Trouble spots", body: spots.map(\.title).joined(separator: ", "), symbol: "scope"))
            steps += drill.steps.prefix(4)
        }
        let songs = ExtraContent.songs.lessons
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        let song = songs[day % songs.count]
        steps.append(.info(title: "Song: \(song.title)", body: song.summary, symbol: "music.mic"))
        steps += song.steps.filter { if case .info = $0 { false } else { true } }
        return Lesson(id: "daily-session", title: "Today's session", summary: "Warm-up, next lesson, trouble spots and a song.",
                      steps: steps, minutes: max(5, steps.count / 2))
    }
}
