import Foundation

/// Simple backing tracks (Phase 4): bass on the chord roots and a soft drum groove, synthesised so
/// there are no audio files to license. Played with headphones in lessons (the mic would hear a
/// speaker), or out loud in Jam.
struct BackingTrack: Sendable {
    struct Progression: Hashable, Identifiable, Sendable {
        var id: String { name }
        var name: String
        /// One chord per bar.
        var chords: [String]
        var beatsPerBar: Int = 4
        var bpm: Double
    }

    static let progressions: [Progression] = [
        Progression(name: "G – C – D – G", chords: ["G", "C", "D", "G"], bpm: 80),
        Progression(name: "Am – F – C – G", chords: ["Am", "F", "C", "G"], bpm: 80),
        Progression(name: "C – Am – F – G", chords: ["C", "Am", "F", "G"], bpm: 90),
        Progression(name: "Em – C – G – D", chords: ["Em", "C", "G", "D"], bpm: 90),
        Progression(name: "12-bar blues in A", chords: ["A", "A", "A", "A", "D", "D", "A", "A", "E", "D", "A", "E"], bpm: 90),
        Progression(name: "12-bar blues in E", chords: ["E", "E", "E", "E", "A", "A", "E", "E", "A", "A", "E", "E"], bpm: 90),
        Progression(name: "Waltz: G – D", chords: ["G", "G", "D", "G"], beatsPerBar: 3, bpm: 100),
    ]

    var sampleRate: Double = 48_000
    var drums = true
    var bass = true
    var volume: Float = 0.5

    /// `bars` bars of the progression (looping its chords) at `bpm`.
    func render(chords: [String], beatsPerBar: Int = 4, bars: Int, bpm: Double) -> [Float] {
        let beat = 60 / bpm
        let total = Int(Double(bars * beatsPerBar) * beat * sampleRate) + Int(sampleRate)
        var out = [Float](repeating: 0, count: total)
        var noise = SeededRandom(seed: 11)
        for bar in 0..<bars {
            let chord = chords[bar % chords.count]
            for b in 0..<beatsPerBar {
                let t = Double(bar * beatsPerBar + b) * beat
                if drums {
                    if beatsPerBar == 3 {
                        if b == 0 { add(kick(), at: t, to: &out) } else { add(snare(&noise, level: 0.5), at: t, to: &out) }
                    } else {
                        if b % 2 == 0 { add(kick(), at: t, to: &out) } else { add(snare(&noise, level: 1), at: t, to: &out) }
                    }
                    add(hat(&noise), at: t, to: &out)
                    if beatsPerBar == 4 { add(hat(&noise, level: 0.6), at: t + beat / 2, to: &out) }
                }
                if bass, let root = Self.root(of: chord) {
                    // Root on 1, fifth on 3 (4/4); root on 1 (3/4).
                    let note: Int? = b == 0 ? root : (beatsPerBar == 4 && b == 2 ? root + 7 : nil)
                    if let note { add(bassNote(midi: note, length: beat * 1.8), at: t, to: &out) }
                }
            }
        }
        for i in out.indices { out[i] = max(-1, min(1, out[i] * volume)) }
        return out
    }

    /// Bass-register root (E1…D#2) of a chord name like "Am", "F#m7", "Cadd9".
    static func root(of chord: String) -> Int? {
        guard let first = chord.first, let base = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11][String(first)] else { return nil }
        var pc = base
        if chord.dropFirst().first == "#" { pc += 1 } else if chord.dropFirst().first == "b" { pc -= 1 }
        pc = (pc + 12) % 12
        return 28 + (pc - 4 + 12) % 12   // 28 = E1
    }

    // MARK: Voices

    private func add(_ clip: [Float], at time: Double, to out: inout [Float]) {
        let start = Int(time * sampleRate)
        for (i, s) in clip.enumerated() where start + i < out.count { out[start + i] += s }
    }

    private func kick() -> [Float] {
        let n = Int(0.25 * sampleRate)
        var phase = 0.0
        return (0..<n).map { i in
            let t = Double(i) / sampleRate
            let f = 50 + 70 * exp(-t * 30)
            phase += 2 * .pi * f / sampleRate
            return Float(sin(phase) * exp(-t * 14) * 0.9)
        }
    }

    private func snare(_ rng: inout SeededRandom, level: Float) -> [Float] {
        let n = Int(0.18 * sampleRate)
        return (0..<n).map { i in
            let t = Double(i) / sampleRate
            let white = Double(rng.next() % 2001) / 1000 - 1
            return Float((white * 0.5 + sin(2 * .pi * 185 * t) * 0.3) * exp(-t * 22)) * level * 0.6
        }
    }

    private func hat(_ rng: inout SeededRandom, level: Float = 1) -> [Float] {
        let n = Int(0.04 * sampleRate)
        var last = 0.0
        return (0..<n).map { i in
            let t = Double(i) / sampleRate
            let white = Double(rng.next() % 2001) / 1000 - 1
            let high = white - last   // crude high-pass
            last = white
            return Float(high * exp(-t * 90) * 0.12) * level
        }
    }

    private func bassNote(midi: Int, length: Double) -> [Float] {
        let f = 440 * pow(2, Double(midi - 69) / 12)
        let n = Int(length * sampleRate)
        return (0..<n).map { i in
            let t = Double(i) / sampleRate
            let env = min(1, t * 200) * exp(-t * 2.2) * (t > length - 0.05 ? max(0, (length - t) / 0.05) : 1)
            return Float((sin(2 * .pi * f * t) + 0.3 * sin(4 * .pi * f * t)) * env * 0.5)
        }
    }
}
