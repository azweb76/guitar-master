import AVFoundation
import Foundation

/// Thread-safe box for small values shared with the audio thread.
final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
    func mutate<T>(_ change: (inout Value) -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        return change(&stored)
    }
}

/// Where the app's sound comes from: the iPhone mic, or (in the simulator) a scripted synth guitar
/// that plays whatever the screen asks it to. Each listening screen starts one when it appears.
///
/// Samples arrive on `queue`, a serial analysis queue; everything listening-related runs there.
/// "Engine time" is seconds of audio delivered since `start`, the clock `ListeningEngine` uses.
@MainActor
final class AudioInput {
    static var isSimulated: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        ProcessInfo.processInfo.environment["GM_SIMULATED_AUDIO"] == "1"
        #endif
    }

    nonisolated let queue = DispatchQueue(label: "guitarmaster.listening", qos: .userInteractive)
    private(set) var isRunning = false
    private var source: AudioSource?
    private var mic: MicrophoneSource? { source as? MicrophoneSource }
    private(set) var scripted: ScriptedSource?

    private struct Clock { var delivered = 0; var rate = 48_000.0; var hostOrigin: UInt64? }
    nonisolated private let clock = Locked(Clock())

    enum InputError: LocalizedError {
        case microphoneDenied
        var errorDescription: String? { "Microphone access is off. Turn it on in Settings → Guitar Master → Microphone." }
    }

    /// Starts listening. `consumer` gets mono samples and their sample rate on `queue`.
    func start(_ consumer: @escaping (_ samples: [Float], _ sampleRate: Double) -> Void) async throws {
        stop()
        let source: AudioSource
        if Self.isSimulated {
            let scripted = ScriptedSource()
            self.scripted = scripted
            source = scripted
        } else {
            guard await AudioSessionController.requestMicrophone() else { throw InputError.microphoneDenied }
            try await AudioSessionController.activateForListening()
            source = MicrophoneSource()
        }
        clock.value = Clock(rate: source.sampleRate)
        let clock = self.clock
        let queue = self.queue
        try source.start { samples, host in
            let rate = clock.mutate { c -> Double in
                if c.hostOrigin == nil, let host { c.hostOrigin = host - AVAudioTime.hostTime(forSeconds: Double(c.delivered) / c.rate) }
                c.delivered += samples.count
                return c.rate
            }
            queue.async { consumer(samples, rate) }
        }
        // The mic only knows its hardware rate once running.
        clock.mutate { $0.rate = source.sampleRate }
        self.source = source
        isRunning = true
    }

    func stop() {
        guard let source else { return }
        source.stop()
        self.source = nil
        scripted = nil
        isRunning = false
        if !Self.isSimulated { AudioSessionController.deactivate() }
    }

    /// Engine time of the newest delivered sample.
    nonisolated var now: Double {
        let c = clock.value
        return Double(c.delivered) / c.rate
    }

    nonisolated var sampleRate: Double { clock.value.rate }

    nonisolated func engineTime(forHost host: UInt64) -> Double? {
        let c = clock.value
        guard let origin = c.hostOrigin, host >= origin else { return nil }
        return AVAudioTime.seconds(forHostTime: host - origin)
    }

    /// Plays the metronome click. Returns the engine time the click reaches the mic (to blank it and
    /// to put the beat grid on it). Simulated: silent, the beat is "now".
    func playClick() -> Double {
        if let mic, let host = mic.playClick(), let t = engineTime(forHost: host) { return t }
        return now + 0.02
    }

    /// Plays a demo through the speaker; returns the engine-time range to ignore while it sounds
    /// (the mic would hear it). Simulated: plays on a separate output so it isn't "heard".
    func playDemo(_ samples: [Float], sampleRate: Double = 48_000) -> ClosedRange<Double>? {
        let duration = Double(samples.count) / sampleRate
        if let mic, mic.play(samples: samples) != nil {
            let start = now
            return start...(start + duration + 0.25)
        }
        demoPlayer.play(samples, sampleRate: sampleRate)
        return nil
    }

    private lazy var demoPlayer = DemoOutput()

    /// Simulator only: the synth guitar plays `clip` at an engine time.
    func play(_ clip: [Float], at time: Double) {
        scripted?.schedule(clip, at: time)
    }

    // MARK: Recording (Listening lab / fixtures)

    func startRecording(to url: URL) throws { try mic?.startRecording(to: url) }
    func stopRecording() { mic?.stopRecording() }
}

/// Real-time stream of near-silence with synthesised clips mixed in at requested times (simulator).
final class ScriptedSource: AudioSource, @unchecked Sendable {
    let name = "Simulated guitar"
    let sampleRate = 48_000.0
    private let lock = NSLock()
    private var clips: [(start: Int, samples: [Float])] = []
    private var position = 0
    private var timer: DispatchSourceTimer?
    private let timerQueue = DispatchQueue(label: "guitarmaster.scripted", qos: .userInteractive)
    private let chunk = 256
    private var noise = SeededRandom(seed: 5)

    func schedule(_ samples: [Float], at time: Double) {
        lock.lock()
        clips.append((max(position, Int(time * sampleRate)), samples))
        lock.unlock()
    }

    func start(_ onSamples: @escaping ([Float], UInt64?) -> Void) throws {
        let timer = DispatchSource.makeTimerSource(queue: timerQueue)
        timer.schedule(deadline: .now(), repeating: Double(chunk) / sampleRate, leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            var out = [Float](repeating: 0, count: self.chunk)
            for i in out.indices { out[i] = self.noise.nextSigned() * 0.0004 }   // room, well under the gate
            self.lock.lock()
            let start = self.position
            let end = start + self.chunk
            for clip in self.clips where clip.start < end && clip.start + clip.samples.count > start {
                let from = max(start, clip.start)
                let to = min(end, clip.start + clip.samples.count)
                for i in from..<to { out[i - start] += clip.samples[i - clip.start] }
            }
            self.clips.removeAll { $0.start + $0.samples.count <= end }
            self.position = end
            self.lock.unlock()
            onSamples(out, mach_absolute_time())
        }
        self.timer = timer
        timer.resume()
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }
}

/// Output-only player for demo tones when there's no mic engine (simulator).
final class DemoOutput {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var format: AVAudioFormat?

    func play(_ samples: [Float], sampleRate: Double, loops: Bool = false) {
        if format?.sampleRate != sampleRate {
            engine.stop()
            if format != nil { engine.disconnectNodeOutput(player) } else { engine.attach(player) }
            let f = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
            engine.connect(player, to: engine.mainMixerNode, format: f)
            format = f
        }
        guard let format, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        if !engine.isRunning { try? engine.start() }
        player.scheduleBuffer(buffer, at: nil, options: loops ? .loops : [], completionHandler: nil)
        if !player.isPlaying { player.play() }
    }

    func stop() {
        player.stop()
        engine.stop()
    }
}
