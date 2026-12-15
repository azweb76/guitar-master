import Foundation

/// Equal-tempered pitch helpers. MIDI note numbers throughout (E2 = 40, A4 = 69).
enum Pitch {
    static let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]

    static func frequency(midi: Double, referenceHz: Double = 440) -> Double {
        referenceHz * pow(2, (midi - 69) / 12)
    }

    /// Fractional MIDI number for a frequency (69.0 = A4 at the reference pitch).
    static func midi(frequency: Double, referenceHz: Double = 440) -> Double {
        69 + 12 * log2(frequency / referenceHz)
    }

    /// Nearest note and how far off it is, in cents (−50…+50).
    static func nearest(frequency: Double, referenceHz: Double = 440) -> (midi: Int, cents: Double) {
        let m = midi(frequency: frequency, referenceHz: referenceHz)
        let rounded = Int(m.rounded())
        return (rounded, (m - Double(rounded)) * 100)
    }

    static func pitchClass(_ midi: Int) -> Int { ((midi % 12) + 12) % 12 }

    static func name(midi: Int, withOctave: Bool = true) -> String {
        let n = names[pitchClass(midi)]
        return withOctave ? "\(n)\(midi / 12 - 1)" : n
    }

    /// Parses "E2", "F#3", "Bb4", "C♯5".
    static func parse(_ text: String) -> Int? {
        var s = Substring(text.replacingOccurrences(of: "♯", with: "#").replacingOccurrences(of: "♭", with: "b"))
        guard let letter = s.first, let base = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11][String(letter).uppercased()] else { return nil }
        s = s.dropFirst()
        var pc = base
        if s.first == "#" { pc += 1; s = s.dropFirst() } else if s.first == "b" { pc -= 1; s = s.dropFirst() }
        guard let octave = Int(s) else { return nil }
        return (octave + 1) * 12 + pc
    }
}
