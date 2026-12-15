import Foundation

/// After each onset, averages the chord spectrum over a short window (skipping the pick attack)
/// and hands back one `ChromaMatcher.Observation` per strum (design §5.3).
struct StrumCollector {
    /// Start collecting this long after the onset (pick noise dies away).
    var skip = 0.12
    /// Stop collecting this long after the onset.
    var length = 0.18
    var referenceHz = 440.0

    private var onsetTime: Double?
    private var sum: [Float] = []
    private var count = 0

    /// Feed every frame along with the engine's latest chord spectrum. Returns an observation
    /// (and the onset it belongs to) once the window after an onset has been collected.
    mutating func update(_ frame: ListeningFrame, chromaPower: [Float], binHz: Double) -> (observation: ChromaMatcher.Observation, onsetTime: Double)? {
        // A strum sweeps six strings over ~50–80 ms and can fire more than one onset: anything before
        // collection starts belongs to the strum already in progress, which keeps its first onset.
        if let t = frame.onsetTime, onsetTime.map({ t >= $0 + skip }) ?? true {
            // A new strum before the previous finished: finish the old one if it has data, else restart.
            let finished = finish(binHz: binHz)
            onsetTime = t
            sum = []
            count = 0
            if finished != nil { return finished }
        }
        guard let start = onsetTime else { return nil }
        if frame.chroma != nil, frame.time >= start + skip, frame.time <= start + skip + length, !chromaPower.isEmpty {
            if sum.isEmpty { sum = chromaPower } else if sum.count == chromaPower.count { for i in sum.indices { sum[i] += chromaPower[i] } }
            count += 1
        }
        if frame.time > start + skip + length { return finish(binHz: binHz) }
        return nil
    }

    private mutating func finish(binHz: Double) -> (observation: ChromaMatcher.Observation, onsetTime: Double)? {
        defer { onsetTime = nil; sum = []; count = 0 }
        guard let start = onsetTime, count > 0 else { return nil }
        let power = sum.map { $0 / Float(count) }
        let observation = ChromaMatcher.Observation(
            chroma: ChromaMatcher.chroma(power: power, binHz: binHz, referenceHz: referenceHz),
            bass: ChromaMatcher.bassPitchClass(power: power, binHz: binHz, referenceHz: referenceHz),
            power: power, binHz: binHz, referenceHz: referenceHz)
        return (observation, start)
    }
}
