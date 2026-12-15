import Foundation

/// Tracks beyond the v1 four, filled in by later phases (Songs, Scales). Placement's top level
/// points at the first song, so this always holds at least that.
enum ExtraContent {
    static var tracks: [Track] { [songs] }

    static let songs = Track(
        id: "songs", title: "Songs", subtitle: "Public-domain songs with chords and melody.", symbol: "music.mic",
        units: [Unit(id: "songs-1", title: "First songs", lessons: [
            Lesson(id: "songs-amazing-grace", title: "Amazing Grace", summary: "G, C and D in 3/4 feel.", steps: [
                .chordChanges(chords: ["G", "G", "C", "G", "G", "G", "D", "D"], beatsPerChord: 3, bars: 6, bpm: 80),
            ], minutes: 2),
        ])])
}
