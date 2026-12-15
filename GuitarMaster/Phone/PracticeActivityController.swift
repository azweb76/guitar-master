import ActivityKit
import Foundation

/// Runs the lesson's Live Activity (Lock Screen and Dynamic Island): elapsed time, step and target.
@MainActor
final class PracticeActivityController {
    private var activity: Activity<PracticeActivityAttributes>?
    private static let enabledKey = "liveActivity"
    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    func start(lesson: Lesson, state: PracticeActivityAttributes.ContentState) {
        guard Self.isEnabled, activity == nil, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = PracticeActivityAttributes(lessonTitle: lesson.title, startedAt: Date())
        activity = try? Activity.request(attributes: attributes, content: .init(state: state, staleDate: nil))
    }

    func update(_ state: PracticeActivityAttributes.ContentState) {
        guard let activity else { return }
        Task { await activity.update(.init(state: state, staleDate: nil)) }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    /// Short "what to play" text for a step.
    nonisolated static func target(for step: LessonStep?) -> String {
        switch step {
        case .info(let title, _, _): title
        case .pluckAny: "Pluck any string"
        case .note(let midi, _, _): "Play \(Pitch.name(midi: midi, withOctave: false))"
        case .chord(let name, _): "\(name) chord"
        case .melody(let title, _, _): title
        case .chordChanges(let chords, _, _, _): chords.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }.joined(separator: " → ")
        case .strumming(let pattern, _, _): pattern.name
        case .tuneUp: "Tune up"
        case nil: "Done"
        }
    }
}
