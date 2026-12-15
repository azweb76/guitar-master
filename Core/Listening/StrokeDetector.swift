import Foundation

/// Down or up strum from the order the strings start (design §5.4 ❓): a downstroke reaches the 6th
/// string first, an upstroke the 1st. For each string the chord uses, track energy at its pitch
/// (Goertzel, 85 ms window sliding by 2 ms), find when it rises, and correlate the
/// rise times with string order.
enum StrokeDetector {
    struct Result: Equatable, Sendable {
        var stroke: StrumPattern.Stroke
        /// |rank correlation| between string order and rise order, 0…1.
        var confidence: Double
    }

    /// - Parameters:
    ///   - samples: audio from shortly before the onset to ~120 ms after.
    ///   - frequencies: sounding frequency per string (6th string first), nil for strings not played.
    static func detect(_ samples: [Float], sampleRate: Double, frequencies: [Double?],
                       window: Int = 4096, hop: Int = 96, threshold: Double = 0.2) -> Result? {
        // Only strings no other string's harmonics land on: in Em the E3 string is also the low E's
        // octave, so its "start" would be the low E's start.
        let played = cleanStrings(frequencies)
        guard played.count >= 3, samples.count > window + hop * 4 else { return nil }
        let hann = (0..<window).map { 0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(window - 1)) }
        var rises: [(string: Int, time: Double)] = []
        for (string, f) in played {
            var envelope: [Double] = []
            var start = 0
            while start + window <= samples.count {
                envelope.append(goertzel(samples, start: start, window: hann, frequency: f, sampleRate: sampleRate))
                start += hop
            }
            // Measure the rise above what was already ringing (the previous strum in a pattern).
            guard let peakIndex = envelope.indices.max(by: { envelope[$0] < envelope[$1] }) else { continue }
            let base = envelope[0...peakIndex].min() ?? 0
            let level = base + (envelope[peakIndex] - base) * threshold
            guard envelope[peakIndex] > base * 1.2,
                  let i = envelope[0...peakIndex].indices.last(where: { envelope[$0] < level }).map({ $0 + 1 }),
                  i <= peakIndex else { continue }
            var t = Double(i)
            if i > 0 {
                let a = envelope[i - 1], b = envelope[i]
                if b > a { t = Double(i - 1) + (level - a) / (b - a) }
            }
            rises.append((string, t * Double(hop) / sampleRate))
        }
        guard rises.count >= 3 else { return nil }
        let r = spearman(rises.map { Double($0.string) }, rises.map(\.time))
        guard r.isFinite, r != 0 else { return nil }
        return Result(stroke: r > 0 ? .down : .up, confidence: abs(r))
    }

    /// Played strings whose fundamental isn't within 4 % of another played string's harmonic (1–6).
    static func cleanStrings(_ frequencies: [Double?]) -> [(Int, Double)] {
        let played = frequencies.enumerated().compactMap { i, f in f.map { (i, $0) } }
        return played.filter { s, f in
            !played.contains { o, g in
                o != s && (1...6).contains { h in abs(g * Double(h) - f) / f < 0.04 }
            }
        }
    }

    /// Sounding frequencies of a chord shape's strings on a guitar.
    static func frequencies(for shape: ChordShape, guitar: Guitar) -> [Double?] {
        shape.frets.enumerated().map { s, fret in
            fret.map { Pitch.frequency(midi: Double(guitar.tuning.strings[s] + guitar.capo + $0)) * guitar.referenceHz / 440 }
        }
    }

    /// Goertzel power at `frequency` over a windowed segment.
    static func goertzel(_ x: [Float], start: Int, window: [Double], frequency: Double, sampleRate: Double) -> Double {
        let w = 2 * Double.pi * frequency / sampleRate
        let coeff = 2 * cos(w)
        var s1 = 0.0, s2 = 0.0
        for n in window.indices {
            let s = Double(x[start + n]) * window[n] + coeff * s1 - s2
            s2 = s1
            s1 = s
        }
        return s1 * s1 + s2 * s2 - coeff * s1 * s2
    }

    static func spearman(_ a: [Double], _ b: [Double]) -> Double {
        func ranks(_ v: [Double]) -> [Double] {
            let order = v.indices.sorted { v[$0] < v[$1] }
            var r = [Double](repeating: 0, count: v.count)
            var i = 0
            while i < order.count {
                var j = i
                while j + 1 < order.count, v[order[j + 1]] == v[order[i]] { j += 1 }
                let avg = Double(i + j) / 2
                for k in i...j { r[order[k]] = avg }
                i = j + 1
            }
            return r
        }
        let ra = ranks(a), rb = ranks(b)
        let n = Double(a.count)
        let ma = ra.reduce(0, +) / n, mb = rb.reduce(0, +) / n
        var num = 0.0, da = 0.0, db = 0.0
        for i in ra.indices {
            num += (ra[i] - ma) * (rb[i] - mb)
            da += (ra[i] - ma) * (ra[i] - ma)
            db += (rb[i] - mb) * (rb[i] - mb)
        }
        return da > 0 && db > 0 ? num / sqrt(da * db) : 0
    }
}
