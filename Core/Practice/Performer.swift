import Foundation

/// A synthesised player for the simulator and tests: plays what a lesson step asks for.
/// `slip` (0…1) is the chance of a wrong note or chord first, so the simulator shows feedback too.
struct Performer {
    var guitar: Guitar
    var slip: Double = 0
    private var synth: GuitarSynth
    private var rng: SeededRandom

    init(guitar: Guitar, slip: Double = 0, seed: UInt64 = 1) {
        self.guitar = guitar
        self.slip = slip
        synth = GuitarSynth(sampleRate: 48_000, seed: seed)
        rng = SeededRandom(seed: seed &+ 99)
    }

    struct Clip { var offset: Double; var samples: [Float] }

    private var soundingTuning: Tuning {
        Tuning(name: guitar.tuning.name, strings: guitar.tuning.strings.map { $0 + guitar.capo })
    }

    private mutating func pluck(_ midi: Int, length: Double = 1.0) -> [Float] {
        let hz = Pitch.frequency(midi: Double(midi)) * guitar.referenceHz / 440
        return synth.pluck(frequency: hz, duration: length, fundamentalWeight: midi < 50 ? 0.5 : 1)
    }

    private mutating func strum(_ name: String, length: Double = 1.4, upstroke: Bool = false) -> [Float] {
        guard let shape = ChordShape.named(name, on: guitar.tuning) else { return [] }
        return synth.strum(shape, tuning: soundingTuning, duration: length, spread: 0.011, upstroke: upstroke)
    }

    private mutating func slips() -> Bool { slip > 0 && Double(rng.next() % 1000) / 1000 < slip }

    /// "Hear it": what the step should sound like, as one clip (nil for steps with nothing to hear).
    mutating func demo(for step: LessonStep) -> [Float]? {
        switch step {
        case .note(let midi, _, _):
            return pluck(midi, length: 1.6)
        case .chord(let name, _):
            return strum(name, length: 2.0)
        case .melody(_, let notes, let bpm):
            let beat = 60 / bpm
            let first = notes.prefix(4)
            let length = (first.last.map { $0.beat * beat } ?? 0) + 1.2
            var mix = [Float](repeating: 0, count: Int(length * 48_000))
            for (i, n) in first.enumerated() {
                let nextBeat = i + 1 < first.count ? notes[i + 1].beat : n.beat + 2
                let clip = pluck(n.midi, length: (nextBeat - n.beat) * beat + 0.15)
                let start = Int(n.beat * beat * 48_000)
                for j in clip.indices where start + j < mix.count { mix[start + j] += clip[j] }
            }
            return mix
        case .chordChanges(let chords, _, _, _), .strumming(_, let chords, _):
            return chords.first.map { strum($0, length: 2.0) }
        default:
            return nil
        }
    }

    /// Clips for one step. Untimed steps: offsets from now (starting at `delay`).
    /// Timed steps: offsets from the grid's first beat.
    mutating func clips(for step: LessonStep, delay: Double = 1.0) -> [Clip] {
        switch step {
        case .info:
            return []
        case .pluckAny:
            return [Clip(offset: delay, samples: pluck(guitar.midi(string: 3, fret: 0)))]
        case .note(let midi, _, _):
            var clips: [Clip] = []
            var t = delay
            if slips() {
                clips.append(Clip(offset: t, samples: pluck(midi + (rng.next() % 2 == 0 ? 1 : -2), length: 0.9)))
                t += 1.4
            }
            clips.append(Clip(offset: t, samples: pluck(midi)))
            return clips
        case .chord(let name, _):
            var clips: [Clip] = []
            var t = delay
            if slips() {
                let other = ChordShape.openChords.map(\.name).filter { $0 != name }
                clips.append(Clip(offset: t, samples: strum(other[Int(rng.next() % UInt64(other.count))])))
                t += 1.8
            }
            clips.append(Clip(offset: t, samples: strum(name)))
            return clips
        case .melody(_, let notes, let bpm):
            let beat = 60 / bpm
            return notes.enumerated().map { i, n in
                let length = i + 1 < notes.count ? (notes[i + 1].beat - n.beat) * beat + 0.15 : 1.2
                return Clip(offset: delay + n.beat * beat, samples: pluck(n.midi, length: length))
            }
        case .chordChanges(let chords, let beatsPerChord, let bars, let bpm):
            let beat = 60 / bpm
            return (0..<(bars * 4)).map { b in
                Clip(offset: Double(b) * beat, samples: strum(chords[(b / beatsPerChord) % chords.count], length: beat - 0.02))
            }
        case .strumming(let pattern, let chords, let bpm):
            let slot = 60 / bpm / 2
            let totalSlots = chords.count * 4 * 2 * 2
            let played = (0..<totalSlots).filter { pattern.slots[$0 % pattern.slots.count] != nil }
            return played.enumerated().compactMap { i, s in
                guard let stroke = pattern.slots[s % pattern.slots.count] else { return nil }
                let chord = chords[(s / 8) % chords.count]
                // Each strum rings until the next one restarts the strings (or the hand lifts to change).
                let next = i + 1 < played.count ? played[i + 1] : s + 2
                let length = Double(next - s) * slot + 0.02
                return Clip(offset: Double(s) * slot, samples: strum(chord, length: length, upstroke: stroke == .up))
            }
        case .tuneUp:
            return guitar.tuning.strings.indices.map { s in
                Clip(offset: delay + Double(s) * 1.6, samples: pluck(guitar.midi(string: s, fret: 0), length: 1.5))
            }
        }
    }
}
