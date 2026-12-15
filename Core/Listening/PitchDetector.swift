import Accelerate
import Foundation

/// One analysis frame's pitch estimate.
struct PitchEstimate: Equatable, Sendable {
    var frequency: Double
    /// McLeod "clarity" 0…1: how periodic the frame is. Guitar notes are ~0.9+, noise is low.
    var clarity: Double
}

/// McLeod Pitch Method (normalized square difference function), monophonic.
/// Tuned for guitar: 70 Hz (below drop-D low D) to 1.4 kHz (above the 1st string's 20th fret).
final class PitchDetector {
    let sampleRate: Double
    let minFrequency: Double
    let maxFrequency: Double
    /// Pick the first NSDF key maximum within this fraction of the highest one (MPM's k).
    var cutoff: Double = 0.9
    /// Below this clarity, report nothing.
    var minClarity: Double = 0.6

    private var nsdf: [Float] = []

    init(sampleRate: Double, minFrequency: Double = 70, maxFrequency: Double = 1400) {
        self.sampleRate = sampleRate
        self.minFrequency = minFrequency
        self.maxFrequency = maxFrequency
    }

    func estimate(_ frame: [Float]) -> PitchEstimate? {
        frame.withUnsafeBufferPointer { estimate($0) }
    }

    func estimate(_ x: UnsafeBufferPointer<Float>) -> PitchEstimate? {
        let n = x.count
        let maxLag = min(n / 2, Int(sampleRate / minFrequency) + 2)
        let minLag = max(2, Int(sampleRate / maxFrequency))
        guard maxLag > minLag + 2, let base = x.baseAddress else { return nil }
        if nsdf.count != maxLag + 1 { nsdf = [Float](repeating: 0, count: maxLag + 1) }

        // m(τ) = Σ x[j]² + x[j+τ]² over j < n−τ, updated incrementally from the total energy.
        var energy: Float = 0
        vDSP_svesq(base, 1, &energy, vDSP_Length(n))
        var m = 2 * energy
        for tau in 0...maxLag {
            if tau > 0 {
                let a = x[tau - 1], b = x[n - tau]
                m -= a * a + b * b
            }
            var r: Float = 0
            vDSP_dotpr(base, 1, base + tau, 1, &r, vDSP_Length(n - tau))
            nsdf[tau] = m > 1e-9 ? 2 * r / m : 0
        }

        // Key maxima: the highest point of each positive region after the first negative-going zero crossing.
        var keyMaxima: [(lag: Int, value: Float)] = []
        var tau = 1
        while tau < maxLag, nsdf[tau] > 0 { tau += 1 }     // skip the lag-0 lobe
        while tau < maxLag {
            while tau < maxLag, nsdf[tau] <= 0 { tau += 1 }
            var best = (lag: -1, value: Float(-1))
            while tau < maxLag, nsdf[tau] > 0 {
                if nsdf[tau] > best.value, tau >= minLag { best = (tau, nsdf[tau]) }
                tau += 1
            }
            if best.lag > 0, best.lag < maxLag { keyMaxima.append(best) }
        }
        guard let highest = keyMaxima.map(\.value).max(), Double(highest) >= minClarity else { return nil }
        let threshold = Float(cutoff) * highest
        guard let pick = keyMaxima.first(where: { $0.value >= threshold }) else { return nil }

        // Parabolic interpolation around the peak.
        let l = pick.lag
        let y0 = Double(nsdf[l - 1]), y1 = Double(nsdf[l]), y2 = Double(nsdf[l + 1])
        let denom = y0 - 2 * y1 + y2
        let shift = abs(denom) > 1e-12 ? 0.5 * (y0 - y2) / denom : 0
        let period = Double(l) + max(-0.5, min(0.5, shift))
        let peak = y1 - 0.25 * (y0 - y2) * shift
        let frequency = sampleRate / period
        guard frequency >= minFrequency * 0.97, frequency <= maxFrequency * 1.03 else { return nil }
        return PitchEstimate(frequency: frequency, clarity: min(1, peak))
    }
}
