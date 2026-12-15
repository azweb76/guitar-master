import Foundation

/// 12-bin pitch-class profile (C = 0), L2-normalised.
struct Chroma: Equatable, Sendable {
    var bins: [Double]

    static let zero = Chroma(bins: Array(repeating: 0, count: 12))

    init(bins: [Double]) {
        precondition(bins.count == 12)
        self.bins = bins
    }

    var normalized: Chroma {
        let norm = sqrt(bins.reduce(0) { $0 + $1 * $1 })
        return norm > 1e-12 ? Chroma(bins: bins.map { $0 / norm }) : self
    }

    func cosine(_ other: Chroma) -> Double {
        let a = normalized.bins, b = other.normalized.bins
        return zip(a, b).reduce(0) { $0 + $1.0 * $1.1 }
    }

    static func + (l: Chroma, r: Chroma) -> Chroma { Chroma(bins: zip(l.bins, r.bins).map(+)) }
}

/// Builds chroma from a power spectrum and judges "is this the expected chord?" (design §5.3).
enum ChromaMatcher {
    struct SpectralPeak: Equatable {
        var frequency: Double
        var magnitude: Double
    }

    /// Local maxima of the magnitude spectrum between `low` and `high` Hz, at least `floor` × the
    /// strongest peak, with frequencies refined by parabolic interpolation on log magnitude.
    /// Using peaks instead of every bin keeps window leakage from smearing into neighbouring notes.
    static func peaks(power: [Float], binHz: Double, low: Double, high: Double, floor: Double = 0.01) -> [SpectralPeak] {
        let first = max(2, Int(low / binHz)), last = min(power.count - 2, Int(high / binHz) + 1)
        guard first < last else { return [] }
        var found: [SpectralPeak] = []
        for k in first...last where power[k] > power[k - 1] && power[k] >= power[k + 1] {
            let a = log(Double(power[k - 1]) + 1e-20), b = log(Double(power[k]) + 1e-20), c = log(Double(power[k + 1]) + 1e-20)
            let d = a - 2 * b + c
            let shift = abs(d) > 1e-12 ? max(-0.5, min(0.5, 0.5 * (a - c) / d)) : 0
            let f = (Double(k) + shift) * binHz
            guard f >= low, f <= high else { continue }
            found.append(SpectralPeak(frequency: f, magnitude: Double(power[k]).squareRoot()))
        }
        guard let strongest = found.map(\.magnitude).max() else { return [] }
        return found.filter { $0.magnitude >= strongest * floor }
    }

    /// Spectrum → chroma from spectral peaks. Each peak's magnitude (compressed, so one loud string
    /// can't swamp the rest) goes to its nearest pitch class, less the further it is from the semitone centre.
    static func chroma(power: [Float], binHz: Double, referenceHz: Double = 440, low: Double = 75, high: Double = 2000) -> Chroma {
        var bins = [Double](repeating: 0, count: 12)
        for p in peaks(power: power, binHz: binHz, low: low, high: high) {
            let m = Pitch.midi(frequency: p.frequency, referenceHz: referenceHz)
            let nearest = m.rounded()
            let weight = max(0, 1 - abs(m - nearest) * 2)
            bins[Pitch.pitchClass(Int(nearest))] += weight * p.magnitude.squareRoot()
        }
        return Chroma(bins: bins).normalized
    }

    /// The lowest clear peak between 70 and `cutoffHz` — the bass note (C vs Am differ mostly here).
    /// Lowest rather than loudest: an acoustic's low strings put more energy in their harmonics.
    static func bassPitchClass(power: [Float], binHz: Double, referenceHz: Double = 440, cutoffHz: Double = 200) -> Int? {
        let candidates = peaks(power: power, binHz: binHz, low: 70, high: cutoffHz, floor: 0.15)
        guard let lowest = candidates.min(by: { $0.frequency < $1.frequency }) else { return nil }
        return Pitch.pitchClass(Int(Pitch.midi(frequency: lowest.frequency, referenceHz: referenceHz).rounded()))
    }

    /// Strings of `shape` whose note is clearly absent (muted or not pressed), 0 = 6th string.
    /// A string counts as sounding when its fundamental — or, for acoustic low strings with a weak
    /// fundamental, its octave — stands `threshold` times above the spectrum's noise floor.
    /// Strings whose fundamental and octave are both harmonics of a lower sounding string can't be
    /// judged and are never reported (an open B3 in G major hides under the B2's octave).
    static func silentStrings(power: [Float], binHz: Double, shape: ChordShape, tuning: Tuning = .standard,
                              capo: Int = 0, referenceHz: Double = 440, threshold: Double = 2) -> [Int] {
        let levels = stringLevels(power: power, binHz: binHz, shape: shape, tuning: tuning, capo: capo, referenceHz: referenceHz)
        return levels.filter { $0.judgeable && $0.aboveFloor < threshold }.map(\.string)
    }

    struct StringLevel {
        var string: Int
        var midi: Int
        /// Peak magnitude at the note (or its octave) divided by the median spectrum magnitude.
        var aboveFloor: Double
        var judgeable: Bool
    }

    static func stringLevels(power: [Float], binHz: Double, shape: ChordShape, tuning: Tuning = .standard,
                             capo: Int = 0, referenceHz: Double = 440) -> [StringLevel] {
        let sounding: [(string: Int, midi: Int)] = zip(tuning.strings.indices, zip(tuning.strings, shape.frets))
            .compactMap { i, pair in pair.1.map { (i, pair.0 + capo + $0) } }
        let harmonicIntervals = [0, 12, 19, 24, 28, 31]
        func coveredByOther(_ midi: Int, excluding string: Int) -> Bool {
            sounding.contains { $0.string != string && $0.midi <= midi && harmonicIntervals.contains(midi - $0.midi) }
        }
        // A string sounds only if there is a real spectral peak within ±30 cents of its note —
        // the leakage shoulder of a neighbouring note (F4 next to F♯4) is not a peak.
        let allPeaks = peaks(power: power, binHz: binHz, low: 70, high: 2100, floor: 0)
        func level(_ midi: Int) -> Double {
            let f = Pitch.frequency(midi: Double(midi), referenceHz: referenceHz)
            let lo = f * pow(2, -0.30 / 12), hi = f * pow(2, 0.30 / 12)
            return allPeaks.filter { $0.frequency >= lo && $0.frequency <= hi }.map(\.magnitude).max() ?? 0
        }
        let lo = max(1, Int(70 / binHz)), hi = min(power.count - 1, Int(2000 / binHz))
        guard lo < hi else { return [] }
        let mags = power[lo...hi].map { Double($0).squareRoot() }.sorted()
        let floor = max(mags[mags.count / 2], 1e-9)
        return sounding.map { s in
            let fundamentalFree = !coveredByOther(s.midi, excluding: s.string)
            let octaveFree = !coveredByOther(s.midi + 12, excluding: s.string)
            var best = 0.0
            if fundamentalFree { best = max(best, level(s.midi)) }
            if octaveFree { best = max(best, level(s.midi + 12)) }
            return StringLevel(string: s.string, midi: s.midi, aboveFloor: best / floor, judgeable: fundamentalFree || octaveFree)
        }
    }

    /// Expected chroma of a shape on a tuning: each sounding string adds its fundamental and the
    /// harmonics a guitar string really has (octave, twelfth = fifth, double octave, major third).
    static func template(for shape: ChordShape, tuning: Tuning, capo: Int = 0) -> Chroma {
        var bins = [Double](repeating: 0, count: 12)
        let harmonics: [(semitones: Int, weight: Double)] = [(0, 1.0), (12, 0.6), (19, 0.4), (24, 0.3), (28, 0.2)]
        for note in shape.notes(on: tuning, capo: capo) {
            for h in harmonics { bins[Pitch.pitchClass(note + h.semitones)] += h.weight }
        }
        return Chroma(bins: bins).normalized
    }

    enum Verdict: String, Sendable {
        case right, close, wrong
    }

    struct Judgement: Sendable {
        var verdict: Verdict
        var expectedScore: Double
        /// Best-scoring wrong chord and its score.
        var rival: (name: String, score: Double)?
        /// Strings that should sound but don't (likely muted or not pressed down), 0 = 6th string.
        var silentStrings: [Int]
        var bassMatches: Bool?
    }

    struct Settings: Sendable {
        /// Cosine similarity needed to count as the expected chord (a lesson knows what to expect).
        var minScore = 0.75
        /// Free play has no expectation, so naming a chord needs a stronger, clearer match —
        /// a few single strings left ringing must not be named as a chord.
        var identifyMinScore = 0.82
        var identifyMargin = 0.05
        /// The expected chord must beat the best wrong candidate by this much.
        var margin = 0.03
        /// Score bonus when the lowest note matches the shape's bass.
        var bassBonus = 0.02
        /// Score penalty per string a candidate needs that isn't sounding.
        var silentPenalty = 0.08
    }

    /// What the engine heard after a strum: chroma plus the spectrum it came from.
    struct Observation: Sendable {
        var chroma: Chroma
        var bass: Int?
        var power: [Float]
        var binHz: Double
        var referenceHz: Double = 440
    }

    /// Plausibility of one shape: chroma similarity, adjusted for the bass note and for strings it
    /// needs that aren't sounding (this is what separates C from Em: Em needs the low E and A strings).
    static func score(_ shape: ChordShape, _ o: Observation, tuning: Tuning, capo: Int, settings: Settings) -> (score: Double, silent: [Int], bassMatches: Bool?) {
        var s = o.chroma.cosine(template(for: shape, tuning: tuning, capo: capo))
        let bassMatches = o.bass.flatMap { b in shape.bassPitchClass(on: tuning, capo: capo).map { $0 == b } }
        if bassMatches == true { s += settings.bassBonus }
        let silent = o.power.isEmpty ? [] : silentStrings(power: o.power, binHz: o.binHz, shape: shape, tuning: tuning, capo: capo, referenceHz: o.referenceHz)
        s -= settings.silentPenalty * Double(silent.count)
        return (s, silent, bassMatches)
    }

    static func judge(
        _ observation: Observation,
        expected: ChordShape,
        candidates: [ChordShape] = ChordShape.openChords,
        tuning: Tuning = .standard,
        capo: Int = 0,
        settings: Settings = Settings()
    ) -> Judgement {
        let mine = score(expected, observation, tuning: tuning, capo: capo, settings: settings)
        // Judge the shape on chroma alone first; a silent string makes it "close", not "wrong".
        let expectedScore = mine.score + settings.silentPenalty * Double(mine.silent.count)

        let rivals = candidates
            .filter { $0.pitchClasses(on: tuning, capo: capo) != expected.pitchClasses(on: tuning, capo: capo) }
            .map { (name: $0.name, score: score($0, observation, tuning: tuning, capo: capo, settings: settings).score) }
        let rival = rivals.max { $0.score < $1.score }

        let beatsRivals = rival.map { expectedScore - $0.score >= settings.margin } ?? true
        let verdict: Verdict
        if expectedScore >= settings.minScore && beatsRivals {
            verdict = mine.silent.isEmpty ? .right : .close
        } else if expectedScore >= settings.minScore - 0.1 && mine.silent.count == 1 && (rival.map { expectedScore >= $0.score } ?? true) {
            verdict = .close
        } else {
            verdict = .wrong
        }
        return Judgement(verdict: verdict, expectedScore: expectedScore, rival: rival, silentStrings: mine.silent, bassMatches: mine.bassMatches)
    }

    /// Free play: best-matching chord, when one clearly stands out.
    static func identify(_ observation: Observation, candidates: [ChordShape] = ChordShape.openChords, tuning: Tuning = .standard,
                         settings: Settings = Settings()) -> (shape: ChordShape, score: Double)? {
        // A single low note's overtones (octave, fifth, major third) look like a major chord, so a
        // shape is only named when every string it needs is actually sounding.
        let scored = candidates
            .map { ($0, score($0, observation, tuning: tuning, capo: 0, settings: settings)) }
            .filter { $0.1.silent.isEmpty }
            .map { ($0.0, $0.1.score) }
            .sorted { $0.1 > $1.1 }
        guard let best = scored.first, best.1 >= settings.identifyMinScore else { return nil }
        if scored.count > 1, best.1 - scored[1].1 < settings.identifyMargin { return nil }
        return best
    }
}
