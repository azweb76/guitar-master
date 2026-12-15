#if os(iOS)
import ActivityKit
import Foundation

/// The Lock Screen / Dynamic Island practice timer during a lesson.
struct PracticeActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var step: Int
        var steps: Int
        /// What to play now: "G chord", "Play E", "Folk strum · 80 bpm".
        var target: String
        var bpm: Int?
    }

    var lessonTitle: String
    var startedAt: Date
}
#endif
