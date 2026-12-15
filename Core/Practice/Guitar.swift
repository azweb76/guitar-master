import Foundation

/// One of your guitars (design §5.7). Tuning, reference pitch, capo and listening calibration
/// belong to the guitar; progress belongs to the person.
struct Guitar: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var tuning: Tuning = .standard
    /// A = this many Hz. 440 unless the guitar is kept in tune with itself at another pitch.
    var referenceHz: Double = 440
    var capo: Int = 0
    /// Loudness gate (linear RMS) from the level check: this guitar in its usual spot.
    var sensitivityGate: Double = 0.004
    /// Measured round trip from a sound to our onset timestamp, subtracted when grading timing.
    var latencyOffset: Double = 0
    var lastTuned: Date?
    /// Last edit, for iCloud merges.
    var updatedAt: Date?

    /// "Standard" / "DADGAD" / "D A D G B D", plus capo and pitch when they're not the defaults.
    var tuningSummary: String {
        var parts = [tuning.name]
        if capo > 0 { parts.append("capo \(capo)") }
        if abs(referenceHz - 440) >= 0.5 { parts.append("A = \(Int(referenceHz.rounded())) Hz") }
        return parts.joined(separator: " · ")
    }

    /// Sounding pitch of a string at a fret (capo included).
    func midi(string: Int, fret: Int) -> Int { tuning.strings[string] + capo + fret }

    static let starter = Guitar(name: "My guitar")
}

/// Where a pitch can be played on the neck.
struct FretPosition: Codable, Hashable, Sendable {
    /// 0 = 6th (lowest) string.
    var string: Int
    /// Frets above the capo (0 = open, or the capo).
    var fret: Int

    /// "6th string, 3rd fret" style label, string numbered the guitarist's way.
    var label: String {
        let s = Fretboard.stringNumber(string)
        return fret == 0 ? "\(s.ordinal) string, open" : "\(s.ordinal) string, \(fret.ordinal) fret"
    }
}

enum Fretboard {
    /// Guitarists number strings 1 (thinnest) to 6 (thickest).
    static func stringNumber(_ index: Int, count: Int = 6) -> Int { count - index }

    /// Every place `midi` sounds on `guitar` up to `maxFret`, lowest fret first.
    static func positions(of midi: Int, on guitar: Guitar, maxFret: Int = 12) -> [FretPosition] {
        guitar.tuning.strings.indices.compactMap { s in
            let fret = midi - guitar.tuning.strings[s] - guitar.capo
            return (0...maxFret).contains(fret) ? FretPosition(string: s, fret: fret) : nil
        }
        .sorted { ($0.fret, -$0.string) < ($1.fret, -$1.string) }
    }

    /// The beginner-friendly spot: lowest fret, preferring higher strings on ties.
    static func preferredPosition(of midi: Int, on guitar: Guitar) -> FretPosition? {
        positions(of: midi, on: guitar, maxFret: 12).first
    }
}

extension Int {
    /// 1st, 2nd, 3rd, 4th…
    var ordinal: String {
        let suffix: String
        switch (self % 10, self % 100) {
        case (_, 11...13): suffix = "th"
        case (1, _): suffix = "st"
        case (2, _): suffix = "nd"
        case (3, _): suffix = "rd"
        default: suffix = "th"
        }
        return "\(self)\(suffix)"
    }
}
