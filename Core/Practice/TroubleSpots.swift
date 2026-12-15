import Foundation

/// Trouble spots (design §3, Phase 2): the notes and chords you miss most, from lesson mistakes,
/// turned into a short drill.
enum TroubleSpots {
    struct Spot: Hashable, Identifiable, Sendable {
        enum Target: Hashable, Sendable { case note(Int), chord(String) }
        var target: Target
        var misses: Int
        /// The most common thing heard instead.
        var usuallyHeard: String?

        var id: String { title }
        var title: String {
            switch target {
            case .note(let midi): Pitch.name(midi: midi)
            case .chord(let name): "\(name) chord"
            }
        }
    }

    /// Parses "Wanted G4, heard F4" / "Wanted C, heard Am".
    static func parse(_ mistake: String) -> (wanted: Spot.Target, heard: String)? {
        guard mistake.hasPrefix("Wanted "), let comma = mistake.range(of: ", heard ") else { return nil }
        let wanted = String(mistake[mistake.index(mistake.startIndex, offsetBy: 7)..<comma.lowerBound])
        let heard = String(mistake[comma.upperBound...])
        if ChordShape.named(wanted) != nil { return (.chord(wanted), heard) }
        if wanted.last?.isNumber == true, let midi = Pitch.parse(wanted) { return (.note(midi), heard) }
        return nil
    }

    /// Most-missed targets in the last `days` days.
    static func spots(from sessions: [PracticeSession], days: Int = 30, now: Date = Date(), limit: Int = 5) -> [Spot] {
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        var counts: [Spot.Target: [String: Int]] = [:]
        for session in sessions where session.date >= cutoff {
            for mistake in session.mistakes {
                guard let (wanted, heard) = parse(mistake) else { continue }
                counts[wanted, default: [:]][heard, default: 0] += 1
            }
        }
        return counts.map { target, heard in
            Spot(target: target, misses: heard.values.reduce(0, +), usuallyHeard: heard.max { $0.value < $1.value }?.key)
        }
        .filter { $0.misses >= 2 }
        .sorted { ($0.misses, $1.title) > ($1.misses, $0.title) }
        .prefix(limit).map { $0 }
    }

    /// A drill for the given spots: each target three times.
    static func drill(for spots: [Spot], guitar: Guitar) -> Lesson? {
        guard !spots.isEmpty else { return nil }
        var steps: [LessonStep] = []
        for _ in 0..<3 {
            for spot in spots {
                switch spot.target {
                case .note(let midi):
                    steps.append(.note(midi: midi, position: Fretboard.preferredPosition(of: midi, on: guitar), prompt: nil))
                case .chord(let name):
                    steps.append(.chord(name: name, prompt: "Strum \(name) cleanly"))
                }
            }
        }
        return Lesson(id: "drill-trouble", title: "Trouble spots", summary: "The notes and chords you miss most.", steps: steps, minutes: 3)
    }
}
