import AVFoundation
import Foundation

/// Where the listening engine's samples come from (design §5.6): the mic, synthesised mock audio
/// (simulator and demos), or a recorded WAV fixture. Samples arrive on a background thread.
protocol AudioSource: AnyObject {
    var name: String { get }
    var sampleRate: Double { get }
    /// `samples` is mono Float32; `hostTime` is when the first sample was captured (mach host time), if known.
    func start(_ onSamples: @escaping (_ samples: [Float], _ hostTime: UInt64?) -> Void) throws
    func stop()
}

enum AudioSourceError: LocalizedError {
    case noInput
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .noInput: "No microphone input is available."
        case .unreadable(let name): "Couldn't read \(name)."
        }
    }
}

// MARK: - Microphone

/// Built-in mic through `AVAudioEngine`, plus a click player for the metronome / latency test
/// and an optional recorder that saves raw input as a WAV fixture.
final class MicrophoneSource: AudioSource, @unchecked Sendable {
    let name = "Microphone"
    private let engine = AVAudioEngine()
    private let clickPlayer = AVAudioPlayerNode()
    private var clickBuffer: AVAudioPCMBuffer?
    private var recorder: AVAudioFile?
    private let recorderLock = NSLock()
    private(set) var sampleRate: Double = 48_000

    func start(_ onSamples: @escaping ([Float], UInt64?) -> Void) throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else { throw AudioSourceError.noInput }
        sampleRate = format.sampleRate

        engine.attach(clickPlayer)
        let clickFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        engine.connect(clickPlayer, to: engine.mainMixerNode, format: clickFormat)
        clickBuffer = Self.makeClick(format: clickFormat)

        input.installTap(onBus: 0, bufferSize: 256, format: format) { [weak self] buffer, time in
            guard let channel = buffer.floatChannelData?[0] else { return }
            let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            if let self {
                self.recorderLock.lock()
                try? self.recorder?.write(from: buffer)
                self.recorderLock.unlock()
            }
            onSamples(samples, time.isHostTimeValid ? time.hostTime : nil)
        }
        engine.prepare()
        try engine.start()
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        clickPlayer.stop()
        engine.stop()
        stopRecording()
    }

    /// Plays the metronome click now and returns the host time it should leave the speaker.
    @discardableResult
    func playClick() -> UInt64? {
        guard let clickBuffer, engine.isRunning else { return nil }
        if !clickPlayer.isPlaying { clickPlayer.play() }
        let output = AVAudioSession.sharedInstance().outputLatency + AVAudioSession.sharedInstance().ioBufferDuration
        let when = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.02)
        clickPlayer.scheduleBuffer(clickBuffer, at: AVAudioTime(hostTime: when), options: [], completionHandler: nil)
        return when + AVAudioTime.hostTime(forSeconds: output)
    }

    /// Plays synthesised audio (demo tones) through the speaker. Returns the host time it starts.
    @discardableResult
    func play(samples: [Float]) -> UInt64? {
        guard engine.isRunning, !samples.isEmpty else { return nil }
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        if !clickPlayer.isPlaying { clickPlayer.play() }
        let when = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.02)
        clickPlayer.scheduleBuffer(buffer, at: AVAudioTime(hostTime: when), options: [], completionHandler: nil)
        return when
    }

    func startRecording(to url: URL) throws {
        let format = engine.inputNode.outputFormat(forBus: 0)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 24,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        recorderLock.lock()
        recorder = file
        recorderLock.unlock()
    }

    func stopRecording() {
        recorderLock.lock()
        recorder = nil
        recorderLock.unlock()
    }

    /// Short filtered-noise click: no pitch, so the listener can't mistake it for a note (design §5.5).
    private static func makeClick(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        var synth = GuitarSynth(sampleRate: format.sampleRate, seed: 7)
        let samples = synth.click(amplitude: 0.8)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        return buffer
    }
}

// MARK: - Paced playback (mock and fixtures)

/// Feeds a fixed sample array in real time, in 256-sample chunks, optionally looping.
class PacedSource: AudioSource {
    let name: String
    let sampleRate: Double
    var loops = true
    private var samples: [Float]
    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "guitarmaster.paced-source", qos: .userInteractive)
    private var position = 0
    private let chunk = 256

    init(name: String, samples: [Float], sampleRate: Double) {
        self.name = name
        self.samples = samples
        self.sampleRate = sampleRate
    }

    func start(_ onSamples: @escaping ([Float], UInt64?) -> Void) throws {
        position = 0
        let timer = DispatchSource.makeTimerSource(queue: queue)
        let interval = Double(chunk) / sampleRate
        timer.schedule(deadline: .now(), repeating: interval, leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in
            guard let self, !self.samples.isEmpty else { return }
            if self.position >= self.samples.count {
                guard self.loops else { self.stop(); return }
                self.position = 0
            }
            let end = min(self.position + self.chunk, self.samples.count)
            let slice = Array(self.samples[self.position..<end])
            self.position = end
            onSamples(slice, mach_absolute_time())
        }
        self.timer = timer
        timer.resume()
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }
}

/// Synthesised performance for the simulator: open strings, a short melody, then strummed chords.
final class MockAudioSource: PacedSource {
    init(sampleRate: Double = 48_000) {
        var synth = GuitarSynth(sampleRate: sampleRate, seed: 11)
        var timeline = Timeline(sampleRate: sampleRate, duration: 16)
        var t = 0.5
        for midi in Tuning.standard.strings {
            timeline.add(synth.pluck(frequency: Pitch.frequency(midi: Double(midi)), duration: 0.9, fundamentalWeight: midi < 50 ? 0.5 : 1), at: t)
            t += 0.8
        }
        // Ode to Joy opening on the top strings (public domain).
        for name in ["E4", "E4", "F4", "G4", "G4", "F4", "E4", "D4", "C4", "C4", "D4", "E4"] {
            if let midi = Pitch.parse(name) {
                timeline.add(synth.pluck(frequency: Pitch.frequency(midi: Double(midi)), duration: 0.6), at: t)
            }
            t += 0.4
        }
        t += 0.5
        for shape in [ChordShape.g, .c, .d, .em] {
            timeline.add(synth.strum(shape, duration: 1.4), at: t)
            t += 1.3
        }
        super.init(name: "Mock guitar", samples: timeline.samples, sampleRate: sampleRate)
    }
}

/// A recorded WAV fixture, replayed in real time.
final class FixtureAudioSource: PacedSource {
    init(url: URL) throws {
        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: url) } catch { throw AudioSourceError.unreadable(url.lastPathComponent) }
        let format = file.processingFormat
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw AudioSourceError.unreadable(url.lastPathComponent)
        }
        try file.read(into: buffer)
        guard let channel = buffer.floatChannelData?[0] else { throw AudioSourceError.unreadable(url.lastPathComponent) }
        let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        super.init(name: url.deletingPathExtension().lastPathComponent, samples: samples, sampleRate: format.sampleRate)
        loops = false
    }
}

/// Where recorded fixtures live (Files app → On My iPhone → Guitar Master → Fixtures).
enum FixtureStore {
    static var folder: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = docs.appendingPathComponent("Fixtures", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func all() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        return urls.filter { $0.pathExtension.lowercased() == "wav" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    static func newURL(label: String) -> URL {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let safe = label.replacingOccurrences(of: " ", with: "-").replacingOccurrences(of: "/", with: "-")
        return folder.appendingPathComponent("\(safe)_\(stamp).wav")
    }
}
