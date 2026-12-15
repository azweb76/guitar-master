import Foundation

/// Generates guitar-like test and demo audio: Karplus–Strong plucks, strummed chords, noise.
/// Used by the mock audio source, the tests, and (later) lesson demo tones.
struct GuitarSynth {
    var sampleRate: Double = 48_000
    private var rng: SeededRandom

    init(sampleRate: Double = 48_000, seed: UInt64 = 42) {
        self.sampleRate = sampleRate
        rng = SeededRandom(seed: seed)
    }

    /// One plucked string (Karplus–Strong with a fractional-delay tune and a brightness control).
    /// `fundamentalWeight` < 1 thins the fundamental the way a small acoustic body does on low strings.
    mutating func pluck(frequency: Double, duration: Double, amplitude: Float = 0.5,
                        decay: Double = 0.996, brightness: Double = 0.5, fundamentalWeight: Double = 1) -> [Float] {
        let count = Int(duration * sampleRate)
        let period = sampleRate / frequency
        // The loop reads the oldest sample and averages it with the one after it (one sample newer),
        // so the line plus filter delays intDelay − 0.5, plus the allpass's `frac`. Make that the period.
        let delay = period + 0.5
        let intDelay = Int(delay)
        let frac = delay - Double(intDelay)
        // First-order allpass for the fractional part.
        let c = (1 - frac) / (1 + frac)
        var line = (0..<intDelay).map { _ in Double(rng.nextSigned()) }
        // Low-pass the excitation: lower brightness = softer, more fingered pluck.
        for _ in 0..<Int((1 - brightness) * 4) {
            for i in 1..<line.count { line[i] = 0.5 * (line[i] + line[i - 1]) }
        }
        let mean = line.reduce(0, +) / Double(line.count)
        line = line.map { $0 - mean }
        var out = [Float](repeating: 0, count: count)
        var idx = 0
        var apIn = 0.0, apOut = 0.0
        let peak = line.map(abs).max() ?? 1
        for n in 0..<count {
            let current = line[idx]
            let next = line[(idx + 1) % intDelay]
            let averaged = decay * 0.5 * (current + next)
            let y = c * averaged + apIn - c * apOut
            apIn = averaged
            apOut = y
            line[idx] = y
            idx = (idx + 1) % intDelay
            out[n] = Float(current / peak)
        }
        if fundamentalWeight < 1 {
            // Remove part of the fundamental with a resonant subtraction (a simple band-reject).
            let w = 2 * Double.pi * frequency / sampleRate
            let r = 0.995
            var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
            let a1 = 2 * r * cos(w), a2 = -r * r
            let gain = (1 - r * r) / 2   // unity gain at the resonance
            for n in 0..<count {
                let x = Double(out[n])
                let band = gain * (x - x2) + a1 * y1 + a2 * y2
                x2 = x1; x1 = x
                y2 = y1; y1 = band
                out[n] = Float(x - (1 - fundamentalWeight) * band)
            }
        }
        // Gentle attack ramp (2 ms) to avoid a click, then the string's own decay, and a 40 ms
        // fade at the end: a real string is damped, never cut off (a hard cut sounds like a new pluck).
        let attack = Int(0.002 * sampleRate)
        for n in 0..<min(attack, count) { out[n] *= Float(n) / Float(attack) }
        let release = min(Int(0.04 * sampleRate), count)
        for i in 0..<release { out[count - 1 - i] *= Float(i) / Float(release) }
        return out.map { $0 * amplitude }
    }

    /// A strummed chord: strings plucked low → high (or high → low for an upstroke) `spread` seconds apart.
    mutating func strum(_ shape: ChordShape, tuning: Tuning = .standard, duration: Double = 1.5,
                        spread: Double = 0.012, upstroke: Bool = false, amplitude: Float = 0.25,
                        muted: Set<Int> = []) -> [Float] {
        let count = Int(duration * sampleRate)
        var out = [Float](repeating: 0, count: count)
        var strings = Array(zip(tuning.strings.indices, zip(tuning.strings, shape.frets)))
        if upstroke { strings.reverse() }
        var offset = 0
        for (index, pair) in strings {
            guard let fret = pair.1 else { continue }
            if muted.contains(index) {
                // A muted string: a short dull thud instead of a note.
                let thud = noise(duration: 0.02, amplitude: amplitude * 0.3)
                for (i, s) in thud.enumerated() where offset + i < count { out[offset + i] += s }
            } else {
                let midi = Double(pair.0 + fret)
                let note = pluck(frequency: Pitch.frequency(midi: midi), duration: duration, amplitude: amplitude,
                                 decay: 0.997, brightness: 0.4, fundamentalWeight: midi < 50 ? 0.5 : 1)
                for i in 0..<(count - offset) { out[offset + i] += note[i] }
            }
            offset += Int(spread * sampleRate)
        }
        return out
    }

    mutating func noise(duration: Double, amplitude: Float) -> [Float] {
        (0..<Int(duration * sampleRate)).map { _ in rng.nextSigned() * amplitude }
    }

    /// Pure tone with optional harmonics (amplitudes for partials 1, 2, 3, …).
    func tone(frequency: Double, duration: Double, partials: [Double] = [1], amplitude: Float = 0.5) -> [Float] {
        let count = Int(duration * sampleRate)
        let norm = partials.reduce(0, +)
        return (0..<count).map { n in
            let t = Double(n) / sampleRate
            var v = 0.0
            for (i, a) in partials.enumerated() { v += a * sin(2 * .pi * frequency * Double(i + 1) * t) }
            return Float(v / norm) * amplitude
        }
    }

    /// Short percussive click like the metronome's (filtered noise burst).
    mutating func click(amplitude: Float = 0.6) -> [Float] {
        let n = Int(0.015 * sampleRate)
        return (0..<n).map { i in rng.nextSigned() * amplitude * Float(exp(-Double(i) / (0.003 * sampleRate))) }
    }
}

/// Places clips on a silent timeline (mixing where they overlap).
struct Timeline {
    var sampleRate: Double
    private(set) var samples: [Float] = []

    init(sampleRate: Double, duration: Double) {
        self.sampleRate = sampleRate
        samples = [Float](repeating: 0, count: Int(duration * sampleRate))
    }

    mutating func add(_ clip: [Float], at time: Double) {
        let start = Int(time * sampleRate)
        for (i, s) in clip.enumerated() where start + i < samples.count && start + i >= 0 { samples[start + i] += s }
    }
}

/// Deterministic xorshift so tests and fixtures are repeatable.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
    /// −1…1
    mutating func nextSigned() -> Float { Float(Double(next() % 2_000_001) / 1_000_000 - 1) }
}
