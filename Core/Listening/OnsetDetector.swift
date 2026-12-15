import Foundation

/// Detects plucks and strums with half-wave-rectified spectral flux against an adaptive threshold,
/// gated by loudness. Works on the power spectrum the engine already computes.
struct OnsetDetector {
    /// Flux must exceed `median(recent) * ratio + delta`.
    var ratio: Float = 1.5
    var delta: Float = 0.02
    /// Minimum time between onsets (re-plucks faster than this are merged).
    var refractoryFrames = 8   // ~85 ms at 48 kHz, hop 512: still allows 16ths at 120 BPM (125 ms)
    /// Frames of history for the adaptive threshold.
    var historyFrames = 24

    private var previousMagnitude: [Float] = []
    private var history: [Float] = []
    private var framesSinceOnset = Int.max / 2
    /// Loudness of the last three hops, oldest first.
    private var recentRMS: [Float] = []
    private(set) var lastFlux: Float = 0

    /// - Parameters:
    ///   - power: power spectrum for this frame.
    ///   - rms: frame loudness (linear).
    ///   - gate: frames quieter than this never start an onset.
    mutating func update(power: [Float], rms: Float, gate: Float) -> Bool {
        framesSinceOnset += 1
        let magnitude = power.map { sqrtf($0) }
        defer { previousMagnitude = magnitude }
        guard previousMagnitude.count == magnitude.count else { return false }

        var flux: Float = 0
        var total: Float = 0
        for i in 1..<magnitude.count {
            let d = magnitude[i] - previousMagnitude[i]
            if d > 0 { flux += d }
            total += magnitude[i]
        }
        // Normalise by spectral mass so the threshold doesn't depend on mic gain.
        let normalized = total > 1e-6 ? flux / total : 0
        lastFlux = normalized

        let sorted = history.sorted()
        let median = sorted.isEmpty ? 0 : sorted[sorted.count / 2]
        history.append(normalized)
        if history.count > historyFrames { history.removeFirst() }

        // A pluck adds energy within a few hops; damping a string, a sound stopping, or a ringing note
        // beating against itself also makes flux but doesn't build energy over ~30 ms.
        let reference = recentRMS.first ?? 0
        let rising = rms > reference * 1.1
        recentRMS.append(rms)
        if recentRMS.count > 3 { recentRMS.removeFirst() }
        let isOnset = rms >= gate
            && rising
            && normalized > median * ratio + delta
            && framesSinceOnset >= refractoryFrames
        if isOnset { framesSinceOnset = 0 }
        return isOnset
    }

    mutating func reset() {
        previousMagnitude = []
        history = []
        recentRMS = []
        framesSinceOnset = Int.max / 2
    }
}
