import Foundation

/// Open-position voicings for any tuning (Phase 3: alternate tunings). In standard tuning the
/// familiar shapes are used; otherwise the voicer finds a playable shape in frets 0–4 that sounds
/// the same chord (same pitch classes, root in the bass).
enum ChordVoicer {
    /// The shape to show and grade for `name` on `tuning`.
    static func shape(named name: String, on tuning: Tuning) -> ChordShape? {
        guard let standard = ChordShape.named(name) else { return nil }
        // Standard, or standard shifted as a whole (half-step down): the familiar shapes, like a capo.
        guard tuning.uniformShift == nil else { return standard }
        if let cached = cache.value[Key(name: name, strings: tuning.strings)] { return cached }
        let voiced = voice(name: name, pitchClasses: standard.pitchClasses(on: .standard),
                           bass: standard.bassPitchClass(on: .standard), strings: tuning.strings)
        cache.mutate { $0[Key(name: name, strings: tuning.strings)] = voiced }
        return voiced
    }

    private struct Key: Hashable { var name: String; var strings: [Int] }
    private static let cache = Locked<[Key: ChordShape?]>([:])

    static func voice(name: String, pitchClasses: Set<Int>, bass: Int?, strings: [Int], maxFret: Int = 5) -> ChordShape? {
        // Options per string: muted, or any chord tone in frets 0…maxFret.
        let options: [[Int?]] = strings.map { open in
            [nil] + (0...maxFret).filter { pitchClasses.contains(Pitch.pitchClass(open + $0)) }.map { Optional($0) }
        }
        var best: (shape: [Int?], score: Double)?
        var current: [Int?] = []
        func search(_ s: Int) {
            if s == strings.count {
                if let score = score(current, strings: strings, pitchClasses: pitchClasses, bass: bass),
                   best == nil || score > best!.score {
                    best = (current, score)
                }
                return
            }
            for option in options[s] {
                current.append(option)
                search(s + 1)
                current.removeLast()
            }
        }
        search(0)
        return best.map { ChordShape(name: name, frets: $0.shape) }
    }

    /// Higher is better; nil when unplayable or not the chord.
    private static func score(_ frets: [Int?], strings: [Int], pitchClasses: Set<Int>, bass: Int?) -> Double? {
        // Muted strings only on the bass side, contiguous; at least 4 strings sounding.
        guard let first = frets.firstIndex(where: { $0 != nil }), frets[first...].allSatisfy({ $0 != nil }),
              frets.count - first >= 4 else { return nil }
        let notes = zip(strings, frets).compactMap { open, fret in fret.map { open + $0 } }
        guard Set(notes.map(Pitch.pitchClass)) == pitchClasses else { return nil }
        let inversion = bass.map { Pitch.pitchClass(notes.min()!) != $0 } ?? false
        let fretted = frets.compactMap { $0 }.filter { $0 > 0 }
        // Fingers: a fret shared by several strings at the lowest fret can be one barre.
        let lowest = fretted.min()
        let barred = lowest.map { l in fretted.filter { $0 == l }.count } ?? 0
        let fingers = barred >= 2 ? fretted.count - barred + 1 : fretted.count
        guard fingers <= 4 else { return nil }
        if let lo = fretted.min(), let hi = fretted.max(), hi - lo > 3 { return nil }
        return Double(notes.count) * 10 - Double(fingers) * 3 - Double(fretted.reduce(0, +)) - (inversion ? 40 : 0)
    }
}

extension ChordShape {
    /// `named(_:)` for a guitar's tuning (alternate tunings get their own voicing).
    static func named(_ name: String, on tuning: Tuning) -> ChordShape? {
        ChordVoicer.shape(named: name, on: tuning)
    }
}

extension Tuning {
    /// Semitones from standard when every string is shifted by the same amount (0 for standard), else nil.
    var uniformShift: Int? {
        guard strings.count == Tuning.standard.strings.count else { return nil }
        let shifts = Set(zip(strings, Tuning.standard.strings).map { $0 - $1 })
        return shifts.count == 1 ? shifts.first : nil
    }
}
