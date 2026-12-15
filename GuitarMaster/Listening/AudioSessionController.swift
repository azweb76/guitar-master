import AVFoundation
import Foundation

/// The one owner of `AVAudioSession` (design §5.5). Nothing else calls `setCategory`.
///
/// Activating and deactivating the session can block for a noticeable time, and iOS warns when it
/// happens on the main thread ("can lead to UI unresponsiveness"), so both run on a private
/// serial queue and are awaited.
enum AudioSessionController {
    private static let queue = DispatchQueue(label: "guitarmaster.audio-session", qos: .userInitiated)

    enum SessionError: LocalizedError {
        case failed(String)
        var errorDescription: String? {
            switch self { case .failed(let message): "Couldn't start audio: \(message)" }
        }
    }

    /// Listening needs: record + play (metronome, demo tones), `.measurement` so iOS doesn't apply
    /// voice processing or auto gain (they wreck pitch), and the speaker — `.playAndRecord` otherwise
    /// routes output to the earpiece and the metronome sounds silent.
    static func activateForListening() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                let session = AVAudioSession.sharedInstance()
                do {
                    try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
                    try session.setPreferredSampleRate(48_000)
                    try session.setPreferredIOBufferDuration(256.0 / 48_000)
                    try session.setActive(true)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: SessionError.failed(error.localizedDescription))
                }
            }
        }
    }

    /// Fire-and-forget: lets other apps' audio resume once we stop listening.
    static func deactivate() {
        queue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    static func requestMicrophone() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    /// Bluetooth audio either drops the mic to low-quality HFP or adds A2DP delay; warn about it.
    static var bluetoothRouteWarning: String? {
        let route = AVAudioSession.sharedInstance().currentRoute
        let bluetooth: Set<AVAudioSession.Port> = [.bluetoothHFP, .bluetoothA2DP, .bluetoothLE]
        if route.inputs.contains(where: { bluetooth.contains($0.portType) }) {
            return "Listening through a Bluetooth headset mic. Use the iPhone's built-in mic for accurate notes."
        }
        if route.outputs.contains(where: { bluetooth.contains($0.portType) }) {
            return "Bluetooth audio adds delay to the metronome. Wired headphones or the speaker work best."
        }
        return nil
    }

    static var inputDescription: String {
        let session = AVAudioSession.sharedInstance()
        let input = session.currentRoute.inputs.first?.portName ?? "No input"
        return "\(input) · \(Int(session.sampleRate)) Hz · IO \(String(format: "%.1f", session.ioBufferDuration * 1000)) ms"
    }
}
