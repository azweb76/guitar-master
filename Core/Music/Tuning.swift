import Foundation

/// Open-string pitches, low (6th string) to high (1st string), as MIDI numbers.
struct Tuning: Codable, Hashable, Sendable {
    var name: String
    var strings: [Int]

    static let standard = Tuning(name: "Standard", strings: [40, 45, 50, 55, 59, 64])      // E A D G B E
    static let dropD = Tuning(name: "Drop D", strings: [38, 45, 50, 55, 59, 64])           // D A D G B E
    static let halfStepDown = Tuning(name: "Half-step down", strings: [39, 44, 49, 54, 58, 63])
    static let openG = Tuning(name: "Open G", strings: [38, 43, 50, 55, 59, 62])           // D G D G B D
    static let openD = Tuning(name: "Open D", strings: [38, 45, 50, 54, 57, 62])           // D A D F# A D
    static let dadgad = Tuning(name: "DADGAD", strings: [38, 45, 50, 55, 57, 62])

    static let known: [Tuning] = [.standard, .dropD, .halfStepDown, .openG, .openD, .dadgad]

    /// "E A D G B E"
    var noteNames: String { strings.map { Pitch.name(midi: $0, withOctave: false) }.joined(separator: " ") }
}

/// Turns six plucked open strings into a tuning (design §5.7).
enum TuningRecognizer {
    struct Result: Equatable {
        /// The matched known tuning, or a custom one named by its notes.
        var tuning: Tuning
        var isKnown: Bool
        /// Average offset of all strings from the nearest equal-tempered notes at A = 440, in cents.
        /// A large shared offset means the guitar is tuned to itself, not to a different tuning.
        var sharedOffsetCents: Double
        /// Reference pitch that makes this guitar in tune with itself (440 when there is no shared offset).
        var referenceHz: Double
        /// Strings (0 = 6th string) more than 3 semitones from the matched tuning, or out of order.
        var suspiciousStrings: [Int]
    }

    /// - Parameter frequencies: detected open-string frequencies, 6th string first.
    static func recognize(frequencies: [Double]) -> Result? {
        guard !frequencies.isEmpty, frequencies.allSatisfy({ $0 > 0 }) else { return nil }
        let exact = frequencies.map { Pitch.midi(frequency: $0) }
        // Shared offset: the mean deviation from the nearest semitone (wrapped to ±50 cents).
        let deviations = exact.map { ($0 - $0.rounded()) * 100 }
        let shared = deviations.reduce(0, +) / Double(deviations.count)
        let spread = deviations.map { abs($0 - shared) }.max() ?? 0
        let useShared = abs(shared) >= 15 && spread <= 20
        let offset = useShared ? shared : 0
        let referenceHz = 440 * pow(2, offset / 1200)
        let midis = exact.map { Int(($0 - offset / 100).rounded()) }

        var suspicious: [Int] = []
        for i in 1..<midis.count where midis[i] <= midis[i - 1] { suspicious.append(i) }

        if let match = Tuning.known.first(where: { $0.strings == midis }) {
            return Result(tuning: match, isKnown: true, sharedOffsetCents: offset, referenceHz: referenceHz, suspiciousStrings: suspicious)
        }
        // Closest known tuning by total semitone distance (same string count only).
        let candidates = Tuning.known.filter { $0.strings.count == midis.count }
        if let closest = candidates.min(by: { distance($0.strings, midis) < distance($1.strings, midis) }) {
            for (i, pair) in zip(closest.strings, midis).enumerated() where abs(pair.0 - pair.1) > 3 && !suspicious.contains(i) {
                suspicious.append(i)
            }
        }
        let custom = Tuning(name: midis.map { Pitch.name(midi: $0, withOctave: false) }.joined(separator: " "), strings: midis)
        return Result(tuning: custom, isKnown: false, sharedOffsetCents: offset, referenceHz: referenceHz, suspiciousStrings: suspicious.sorted())
    }

    private static func distance(_ a: [Int], _ b: [Int]) -> Int { zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } }
}
