import Foundation

/// Turns noisy per-frame estimates into a steady note: a note must hold for `holdFrames`
/// consecutive frames before it is reported, and an octave jump away from the current note
/// must hold for `octaveHoldFrames` (design §5.6: octave errors are the classic acoustic failure).
struct NoteStabilizer {
    var holdFrames = 3
    var octaveHoldFrames = 6
    /// Frames without a pitch before the current note is released.
    var releaseFrames = 4

    private(set) var current: Int?
    private var candidate: Int?
    private var candidateCount = 0
    private var silentCount = 0

    /// Feeds one frame's nearest MIDI note (nil when no pitch). Returns the stable note.
    mutating func update(_ midi: Int?) -> Int? {
        guard let midi else {
            silentCount += 1
            candidate = nil
            candidateCount = 0
            if silentCount >= releaseFrames { current = nil }
            return current
        }
        silentCount = 0
        if midi == current {
            candidate = nil
            candidateCount = 0
            return current
        }
        if midi == candidate { candidateCount += 1 } else { candidate = midi; candidateCount = 1 }
        let isOctaveJump = current.map { abs($0 - midi) % 12 == 0 } ?? false
        if candidateCount >= (isOctaveJump ? octaveHoldFrames : holdFrames) {
            current = midi
            candidate = nil
            candidateCount = 0
        }
        return current
    }

    /// A new pluck starts: the next steady note may be anything, octave guard off.
    mutating func noteOnset() {
        current = nil
        candidate = nil
        candidateCount = 0
    }
}
