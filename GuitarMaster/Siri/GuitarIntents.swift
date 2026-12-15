import AppIntents
import Foundation

/// What a Siri / Shortcuts request asks the app to do once it's open.
enum IntentAction: Equatable, Sendable {
    case todaySession, tuner, noteFinder, nextLesson
}

/// Hands intent actions to the app: delivered at once when the app is running, otherwise on launch.
@MainActor
enum IntentRouter {
    static var pending: IntentAction?
    static var handler: ((IntentAction) -> Void)? {
        didSet { if let handler, let action = pending { pending = nil; handler(action) } }
    }

    static func send(_ action: IntentAction) {
        if let handler { handler(action) } else { pending = action }
    }
}

struct StartTodaySessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Today's Session"
    static let description = IntentDescription("Warm-up, your next lesson, trouble spots and a song.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        IntentRouter.send(.todaySession)
        return .result()
    }
}

struct ContinueLessonIntent: AppIntent {
    static let title: LocalizedStringResource = "Continue My Guitar Lesson"
    static let description = IntentDescription("Opens your next lesson.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        IntentRouter.send(.nextLesson)
        return .result()
    }
}

struct OpenTunerIntent: AppIntent {
    static let title: LocalizedStringResource = "Tune My Guitar"
    static let description = IntentDescription("Opens the tuner.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        IntentRouter.send(.tuner)
        return .result()
    }
}

struct PlayNoteFinderIntent: AppIntent {
    static let title: LocalizedStringResource = "Play Note Finder"
    static let description = IntentDescription("A one-minute game: find each note on the neck.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        IntentRouter.send(.noteFinder)
        return .result()
    }
}

struct GuitarShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartTodaySessionIntent(), phrases: [
            "Start guitar practice in \(.applicationName)",
            "Start today's session in \(.applicationName)",
        ], shortTitle: "Today's Session", systemImageName: "list.bullet.clipboard")
        AppShortcut(intent: ContinueLessonIntent(), phrases: [
            "Continue my lesson in \(.applicationName)",
        ], shortTitle: "Next Lesson", systemImageName: "book")
        AppShortcut(intent: OpenTunerIntent(), phrases: [
            "Tune my guitar with \(.applicationName)",
            "Open the \(.applicationName) tuner",
        ], shortTitle: "Tuner", systemImageName: "tuningfork")
        AppShortcut(intent: PlayNoteFinderIntent(), phrases: [
            "Play note finder in \(.applicationName)",
        ], shortTitle: "Note Finder", systemImageName: "scope")
    }
}
