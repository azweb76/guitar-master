import Accelerate
import Foundation

/// What the engine heard in one analysis hop.
struct ListeningFrame: Sendable {
    /// Time of the end of the analysed window, in seconds of audio fed so far.
    var time: Double
    var rms: Float
    var pitch: PitchEstimate?
    /// Nearest note for this frame (unstabilised) and its cents offset.
    var rawNote: (midi: Int, cents: Double)?
    /// The steady note after the stabiliser.
    var stableNote: Int?
    var onset: Bool
    /// Best estimate of when the pluck actually happened (design §5.5: grade on onset time).
    var onsetTime: Double?
    var chroma: Chroma?
    var bass: Int?
}

/// A note or strum the engine is confident about, shaped like PianoMaster's MIDI note-on.
struct NoteEvent: Equatable, Sendable {
    var midi: Int
    var cents: Double
    var clarity: Double
    /// Seconds (same clock as `ListeningFrame.time`), already moved back to the pluck.
    var onsetTime: Double
}

/// The listening pipeline (design §5.1), fed with mono samples from any `AudioSource`.
/// Pure Swift + Accelerate, no AVFoundation, so the tests drive it with synthesised audio.
final class ListeningEngine {
    struct Settings {
        var frameSize = 2048
        var hopSize = 512
        var chromaSize = 8192
        /// Compute chroma every N hops (it uses the larger window).
        var chromaEveryHops = 2
        /// RMS below this is silence (no pitch, no onset). Set by the level check.
        var gate: Float = 0.004
        var referenceHz = 440.0
    }

    let sampleRate: Double
    var settings: Settings
    var onFrame: ((ListeningFrame) -> Void)?
    var onNote: ((NoteEvent) -> Void)?

    private let detector: PitchDetector
    private let spectrum: Spectrum
    private let chromaSpectrum: Spectrum
    private var onsets = OnsetDetector()
    private var stabilizer = NoteStabilizer()
    private var highPass: HighPass

    private var buffer: [Float]
    /// The last second of (high-passed) audio, for strum-direction analysis.
    private var history: [Float] = []
    private var pendingSinceHop = 0
    private var samplesFed = 0
    private var hopCount = 0
    /// Time ranges (seconds) to ignore — the app's own metronome clicks and demo tones (design §5.5).
    private var blanking: [ClosedRange<Double>] = []
    private var lastOnsetTime: Double?
    /// Power spectrum behind the most recent chroma (large window), for per-string checks.
    private(set) var lastChromaPower: [Float] = []
    var chromaBinHz: Double { chromaSpectrum.binHz }
    private var emittedForOnset = false
    /// The steady note just before the latest onset (it may still be ringing).
    private var noteBeforeOnset: Int?

    init(sampleRate: Double, settings: Settings = Settings()) {
        self.sampleRate = sampleRate
        self.settings = settings
        detector = PitchDetector(sampleRate: sampleRate)
        spectrum = Spectrum(size: settings.frameSize, sampleRate: sampleRate)
        chromaSpectrum = Spectrum(size: settings.chromaSize, sampleRate: sampleRate)
        highPass = HighPass(cutoff: 70, sampleRate: sampleRate)
        buffer = [Float](repeating: 0, count: settings.chromaSize)
    }

    /// Seconds of audio fed so far.
    var currentTime: Double { Double(samplesFed) / sampleRate }

    /// Ignore everything heard in `range` (seconds on the engine clock).
    func blank(_ range: ClosedRange<Double>) {
        blanking.append(range)
        blanking.removeAll { $0.upperBound < currentTime - 1 }
    }

    /// Recent audio between two engine times (nil if it's older than the last second or not yet heard).
    func samples(from start: Double, to end: Double) -> [Float]? {
        let historyStart = currentTime - Double(history.count) / sampleRate
        guard start >= historyStart, end <= currentTime, end > start else { return nil }
        let a = Int((start - historyStart) * sampleRate)
        let b = min(history.count, Int((end - historyStart) * sampleRate))
        return Array(history[a..<b])
    }

    func reset() {
        history = []
        buffer = [Float](repeating: 0, count: settings.chromaSize)
        pendingSinceHop = 0
        samplesFed = 0
        hopCount = 0
        onsets.reset()
        stabilizer = NoteStabilizer()
        highPass = HighPass(cutoff: 70, sampleRate: sampleRate)
        blanking = []
        lastOnsetTime = nil
        noteBeforeOnset = nil
    }

    func feed(_ samples: [Float]) {
        samples.withUnsafeBufferPointer { feed($0) }
    }

    func feed(_ samples: UnsafeBufferPointer<Float>) {
        var start = 0
        while start < samples.count {
            let take = min(settings.hopSize - pendingSinceHop, samples.count - start)
            var chunk = Array(samples[start..<(start + take)])
            highPass.process(&chunk)
            buffer.removeFirst(take)
            buffer.append(contentsOf: chunk)
            history.append(contentsOf: chunk)
            let cap = Int(sampleRate)
            if history.count > cap + 4096 { history.removeFirst(history.count - cap) }
            pendingSinceHop += take
            samplesFed += take
            start += take
            if pendingSinceHop == settings.hopSize {
                pendingSinceHop = 0
                analyse()
            }
        }
    }

    private func analyse() {
        hopCount += 1
        let time = currentTime
        let frameStart = buffer.count - settings.frameSize
        let frameDuration = Double(settings.frameSize) / sampleRate
        let isBlanked = blanking.contains { $0.overlaps((time - frameDuration)...time) }

        var frame = ListeningFrame(time: time, rms: 0, pitch: nil, rawNote: nil, stableNote: nil,
                                   onset: false, onsetTime: nil, chroma: nil, bass: nil)
        buffer.withUnsafeBufferPointer { all in
            let window = UnsafeBufferPointer(rebasing: all[frameStart...])
            frame.rms = vDSP.rootMeanSquare(window)
            spectrum.compute(window)
            if !isBlanked {
                frame.onset = onsets.update(power: spectrum.power, rms: frame.rms, gate: settings.gate)
                if frame.rms >= settings.gate, let p = detector.estimate(window) {
                    frame.pitch = p
                    frame.rawNote = Pitch.nearest(frequency: p.frequency, referenceHz: settings.referenceHz)
                }
            } else {
                _ = onsets.update(power: spectrum.power, rms: 0, gate: .infinity)
            }
            if hopCount % settings.chromaEveryHops == 0, frame.rms >= settings.gate, !isBlanked {
                chromaSpectrum.compute(all)
                lastChromaPower = chromaSpectrum.power
                frame.chroma = ChromaMatcher.chroma(power: chromaSpectrum.power, binHz: chromaSpectrum.binHz, referenceHz: settings.referenceHz)
                frame.bass = ChromaMatcher.bassPitchClass(power: chromaSpectrum.power, binHz: chromaSpectrum.binHz, referenceHz: settings.referenceHz)
            }
        }

        if frame.onset {
            // The attack entered the newest hop of the window; place the pluck in the middle of that hop.
            let onsetTime = time - Double(settings.hopSize) / 2 / sampleRate
            frame.onsetTime = onsetTime
            lastOnsetTime = onsetTime
            emittedForOnset = false
            noteBeforeOnset = stabilizer.current
            stabilizer.noteOnset()
        }
        // Until the analysis window has moved past the pluck, it still holds the previous note's
        // ringing: that note can't count as the new one (legato would report it twice). A genuine
        // re-pluck of the same note is still heard, one window later.
        var heard = frame.rawNote?.midi
        if let onset = lastOnsetTime, time - frameDuration < onset, heard != nil, heard == noteBeforeOnset {
            heard = nil
        }
        frame.stableNote = stabilizer.update(heard)

        if let stable = frame.stableNote, !emittedForOnset, let pitch = frame.pitch, let raw = frame.rawNote, raw.midi == stable {
            emittedForOnset = true
            // No recent onset (e.g. a hammer-on): estimate the start from the stabiliser's delay.
            let fallback = time - Double(stabilizer.holdFrames) * Double(settings.hopSize) / sampleRate - frameDuration / 2
            let onsetTime = lastOnsetTime.flatMap { time - $0 < 0.4 ? $0 : nil } ?? fallback
            onNote?(NoteEvent(midi: stable, cents: raw.cents, clarity: pitch.clarity, onsetTime: onsetTime))
        }
        onFrame?(frame)
    }
}

/// One-pole-pair high-pass (2nd-order Butterworth biquad) to drop body thump and room rumble.
struct HighPass {
    private var b0, b1, b2, a1, a2: Float
    private var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0

    init(cutoff: Double, sampleRate: Double) {
        let w = 2 * Double.pi * cutoff / sampleRate
        let q = 1 / 2.0.squareRoot()
        let alpha = sin(w) / (2 * q)
        let cosw = cos(w)
        let a0 = 1 + alpha
        b0 = Float((1 + cosw) / 2 / a0)
        b1 = Float(-(1 + cosw) / a0)
        b2 = b0
        a1 = Float(-2 * cosw / a0)
        a2 = Float((1 - alpha) / a0)
    }

    mutating func process(_ x: inout [Float]) {
        for i in x.indices {
            let input = x[i]
            let y = b0 * input + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = input
            y2 = y1; y1 = y
            x[i] = y
        }
    }
}
