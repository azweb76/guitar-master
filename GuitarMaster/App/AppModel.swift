import Combine
import Foundation
import SwiftUI

/// App state: owns `PracticeData` (saved after every change), the active guitar, and navigation
/// into full-screen flows (lessons, the benchmark, adding a guitar).
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var data: PracticeData
    @Published var selectedTab: Tab = .today
    @Published var activeLesson: LessonRequest?
    @Published var benchmark: BenchmarkRequest?
    @Published var addingGuitar: AddGuitarRequest?

    enum Tab: Hashable { case today, learn, practice, tuner, progress }

    struct LessonRequest: Identifiable { let id = UUID(); var lesson: Lesson }
    struct BenchmarkRequest: Identifiable { let id = UUID(); var experienced: Bool; var allowLowering: Bool }
    struct AddGuitarRequest: Identifiable { let id = UUID(); var replacing: Guitar? }

    private let file: JSONFileStore<PracticeData>

    static let defaultFile = JSONFileStore<PracticeData>.applicationSupport(named: "practice.json")

    init(file: JSONFileStore<PracticeData> = AppModel.defaultFile) {
        self.file = file
        var data = (try? file.load()) ?? PracticeData()
        if ProcessInfo.processInfo.arguments.contains("-resetData") { data = PracticeData() }
        if ProcessInfo.processInfo.arguments.contains("-skipOnboarding"), !data.profile.hasCompletedOnboarding {
            data.profile.hasCompletedOnboarding = true
            data.guitars = [.starter]
            data.activeGuitarID = data.guitars[0].id
        }
        self.data = data
    }

    private func change(_ edit: (inout PracticeData) -> Void) {
        edit(&data)
        do { try file.save(data) } catch { print("GuitarMaster: couldn't save practice data: \(error)") }
    }

    // MARK: Guitars

    var guitar: Guitar { data.activeGuitar ?? .starter }

    func add(_ guitar: Guitar) {
        change {
            if let i = $0.guitars.firstIndex(where: { $0.id == guitar.id }) { $0.guitars[i] = guitar } else { $0.guitars.append(guitar) }
            $0.activeGuitarID = guitar.id
        }
    }

    func update(_ guitar: Guitar) {
        change { data in
            guard let i = data.guitars.firstIndex(where: { $0.id == guitar.id }) else { return }
            data.guitars[i] = guitar
        }
    }

    func switchTo(_ guitar: Guitar) { change { $0.activeGuitarID = guitar.id } }

    func delete(_ guitar: Guitar) {
        change { data in
            data.guitars.removeAll { $0.id == guitar.id }
            if data.activeGuitarID == guitar.id { data.activeGuitarID = data.guitars.first?.id }
        }
    }

    // MARK: Profile

    func completeOnboarding() {
        change {
            $0.profile.hasCompletedOnboarding = true
            if $0.guitars.isEmpty { $0.guitars = [.starter]; $0.activeGuitarID = $0.guitars[0].id }
        }
    }

    func setDailyGoal(_ minutes: Int) { change { $0.profile.dailyGoalMinutes = minutes } }
    func setLeftHanded(_ on: Bool) { change { $0.profile.isLeftHanded = on } }
    func setReminderHour(_ hour: Int?) { change { $0.profile.reminderHour = hour } }

    func resetEverything() {
        change { $0 = PracticeData() }
        selectedTab = .today
    }

    // MARK: Practice

    /// Records a finished lesson; returns true the first time it's completed.
    @discardableResult
    func record(_ result: LessonResult, seconds: Double, title: String) -> Bool {
        var first = false
        change { data in
            if let score = result.score {
                // Games count as practice time and keep a best score, but aren't curriculum lessons.
                data.recordGame(result.lessonID, score: score)
                data.sessions.append(PracticeSession(date: Date(), seconds: seconds, lessonID: nil, guitarID: guitar.id,
                                                     pitchAccuracy: result.pitchAccuracy, mistakes: result.mistakes, kind: title))
            } else {
                first = data.record(result, seconds: seconds, guitarID: guitar.id, kind: title)
            }
        }
        return first
    }

    func setChecksStrokes(_ on: Bool) { change { $0.profile.checksStrokes = on } }

    /// Time spent outside lessons (free play, tuner, metronome) counts toward the daily goal.
    func recordPractice(seconds: Double, kind: String) {
        guard seconds >= 10 else { return }
        change { $0.sessions.append(PracticeSession(date: Date(), seconds: seconds, guitarID: guitar.id, kind: kind)) }
    }

    func applyPlacement(_ outcome: Placement.Outcome, allowLowering: Bool) {
        change { $0.applyPlacement(outcome, allowLowering: allowLowering) }
    }

    func restartPath() { change { $0.restartPath() } }

    func start(_ lesson: Lesson) { activeLesson = LessonRequest(lesson: lesson) }

    var stats: PracticeStats { PracticeStats(sessions: data.sessions) }

    func progress(for lesson: Lesson) -> LessonProgress? { data.lessons[lesson.id] }

    func isUnlocked(_ lesson: Lesson) -> Bool { data.isUnlocked(lesson) }
}
