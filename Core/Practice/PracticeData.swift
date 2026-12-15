import Foundation

/// Everything saved for one person (JSON on device, like the siblings).
struct PracticeData: Codable, Hashable, Sendable {
    var profile = Profile()
    var guitars: [Guitar] = []
    var activeGuitarID: UUID?
    var lessons: [String: LessonProgress] = [:]
    var sessions: [PracticeSession] = []
    var placement: Placement.Outcome?
    var placementHistory: [PlacementRecord] = []
    /// Best game scores by game id.
    var gameBests: [String: Int] = [:]
    /// Tabs the player imported (Phase 3).
    var importedTabs: [Lesson] = []
    // iCloud merge bookkeeping (Phase 3).
    var profileUpdatedAt: Date?
    var deletedGuitarIDs: Set<UUID> = []
    var deletedTabIDs: Set<String> = []

    struct Profile: Codable, Hashable, Sendable {
        var hasCompletedOnboarding = false
        var dailyGoalMinutes = 15
        var isLeftHanded = false
        var reminderHour: Int?
        /// Strum-direction hints in strumming lessons (experimental).
        var checksStrokes = false
    }

    var activeGuitar: Guitar? {
        guitars.first { $0.id == activeGuitarID } ?? guitars.first
    }
}

struct LessonProgress: Codable, Hashable, Sendable {
    var attempts = 0
    var completed = false
    var bestPitch: Double = 0
    var bestTiming: Double?
    var lastPlayed: Date?
}

struct PracticeSession: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var date: Date
    var seconds: Double
    var lessonID: String?
    var guitarID: UUID?
    var pitchAccuracy: Double?
    var timingScore: Double?
    var chordChangesPerMinute: Double?
    var mistakes: [String] = []
    /// "Free play", "Tuner", a lesson title…
    var kind: String
}

struct PlacementRecord: Codable, Hashable, Sendable {
    var date: Date
    var outcome: Placement.Outcome
}

extension PracticeData {
    /// Applies a finished lesson. Returns true the first time it's completed.
    @discardableResult
    mutating func record(_ result: LessonResult, seconds: Double, guitarID: UUID?, date: Date = Date(), kind: String) -> Bool {
        var progress = lessons[result.lessonID] ?? LessonProgress()
        let firstCompletion = !progress.completed && result.isCleanPass
        progress.attempts += 1
        progress.completed = progress.completed || result.isCleanPass
        progress.bestPitch = max(progress.bestPitch, result.pitchAccuracy)
        if let t = result.timingScore { progress.bestTiming = max(progress.bestTiming ?? 0, t) }
        progress.lastPlayed = date
        lessons[result.lessonID] = progress
        sessions.append(PracticeSession(date: date, seconds: seconds, lessonID: result.lessonID, guitarID: guitarID,
                                        pitchAccuracy: result.pitchAccuracy, timingScore: result.timingScore,
                                        chordChangesPerMinute: result.chordChangesPerMinute, mistakes: result.mistakes, kind: kind))
        return firstCompletion
    }

    /// Placement can only go up on a retake; lowering needs "Restart my path" (design §3.2).
    mutating func applyPlacement(_ outcome: Placement.Outcome, date: Date = Date(), allowLowering: Bool = false) {
        placementHistory.append(PlacementRecord(date: date, outcome: outcome))
        if allowLowering || (placement?.rank ?? -1) < outcome.rank { placement = outcome }
    }

    /// Restart my path: clears lesson progress and placement (sessions and streak stay).
    mutating func restartPath() {
        lessons = [:]
        placement = nil
    }

    /// The next lesson: from the placement point, the first one not yet completed.
    var nextLesson: Lesson? {
        let ordered = Curriculum.orderedLessons
        let startIndex = placement.flatMap { p in ordered.firstIndex { $0.id == p.lessonID } } ?? 0
        return ordered[startIndex...].first { lessons[$0.id]?.completed != true } ?? ordered.first { lessons[$0.id]?.completed != true }
    }

    func isUnlocked(_ lesson: Lesson) -> Bool {
        // Everything at or before the placement is open, plus the next lesson after each completed one.
        let ordered = Curriculum.orderedLessons
        guard let index = ordered.firstIndex(where: { $0.id == lesson.id }) else { return true }
        let placementIndex = placement.flatMap { p in ordered.firstIndex { $0.id == p.lessonID } } ?? 0
        if index <= placementIndex { return true }
        if lessons[lesson.id] != nil { return true }
        return index > 0 && lessons[ordered[index - 1].id]?.completed == true
    }
}

/// Streak and daily goal (Arizona Fit's rules: any practice day counts, one rest day allowed between).
struct PracticeStats: Sendable {
    var sessions: [PracticeSession]
    var calendar = Calendar.current

    func minutes(on day: Date) -> Double {
        sessions.filter { calendar.isDate($0.date, inSameDayAs: day) }.reduce(0) { $0 + $1.seconds } / 60
    }

    var practiceDays: Set<Date> { Set(sessions.filter { $0.seconds >= 30 }.map { calendar.startOfDay(for: $0.date) }) }

    /// Consecutive practice days ending today or yesterday-ish, allowing a single rest day between practice days.
    func streak(now: Date) -> Int {
        let days = practiceDays
        var day = calendar.startOfDay(for: now)
        // Today not practised yet: the streak is still alive if yesterday or the day before was.
        if !days.contains(day) {
            day = calendar.date(byAdding: .day, value: -1, to: day)!
            if !days.contains(day) {
                day = calendar.date(byAdding: .day, value: -1, to: day)!
                if !days.contains(day) { return 0 }
            }
        }
        var count = 0
        var restUsed = false
        while true {
            if days.contains(day) {
                count += 1
                restUsed = false
            } else if !restUsed {
                restUsed = true
            } else {
                break
            }
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    func goalDays(goalMinutes: Int, days: Int, now: Date) -> Int {
        (0..<days).filter { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: now)!
            return minutes(on: day) >= Double(goalMinutes)
        }.count
    }

    struct DayMinutes: Identifiable, Hashable { var day: Date; var minutes: Double; var id: Date { day } }

    func minutesByDay(days: Int, now: Date) -> [DayMinutes] {
        (0..<days).reversed().map { offset in
            let day = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -offset, to: now)!)
            return DayMinutes(day: day, minutes: minutes(on: day))
        }
    }

    struct Point: Identifiable, Hashable { var date: Date; var value: Double; var id: Date { date } }

    /// Lesson accuracy over time, by track.
    func accuracy(trackID: String) -> [Point] {
        let ids = Set(Curriculum.track(id: trackID)?.lessons.map(\.id) ?? [])
        return sessions.filter { $0.lessonID.map(ids.contains) ?? false }.compactMap { s in s.pitchAccuracy.map { Point(date: s.date, value: $0) } }
    }

    var chordChangeRate: [Point] {
        sessions.compactMap { s in s.chordChangesPerMinute.map { Point(date: s.date, value: $0) } }
    }
}

// Tolerant decoding: files from older versions (missing newer keys) still load.
extension PracticeData {
    enum CodingKeys: String, CodingKey {
        case profile, guitars, activeGuitarID, lessons, sessions, placement, placementHistory, gameBests, importedTabs, profileUpdatedAt, deletedGuitarIDs, deletedTabIDs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        profile = try c.decodeIfPresent(Profile.self, forKey: .profile) ?? Profile()
        guitars = try c.decodeIfPresent([Guitar].self, forKey: .guitars) ?? []
        activeGuitarID = try c.decodeIfPresent(UUID.self, forKey: .activeGuitarID)
        lessons = try c.decodeIfPresent([String: LessonProgress].self, forKey: .lessons) ?? [:]
        sessions = try c.decodeIfPresent([PracticeSession].self, forKey: .sessions) ?? []
        placement = try c.decodeIfPresent(Placement.Outcome.self, forKey: .placement)
        placementHistory = try c.decodeIfPresent([PlacementRecord].self, forKey: .placementHistory) ?? []
        gameBests = try c.decodeIfPresent([String: Int].self, forKey: .gameBests) ?? [:]
        importedTabs = try c.decodeIfPresent([Lesson].self, forKey: .importedTabs) ?? []
        profileUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .profileUpdatedAt)
        deletedGuitarIDs = try c.decodeIfPresent(Set<UUID>.self, forKey: .deletedGuitarIDs) ?? []
        deletedTabIDs = try c.decodeIfPresent(Set<String>.self, forKey: .deletedTabIDs) ?? []
    }
}

extension PracticeData.Profile {
    enum CodingKeys: String, CodingKey {
        case hasCompletedOnboarding, dailyGoalMinutes, isLeftHanded, reminderHour, checksStrokes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        dailyGoalMinutes = try c.decodeIfPresent(Int.self, forKey: .dailyGoalMinutes) ?? 15
        isLeftHanded = try c.decodeIfPresent(Bool.self, forKey: .isLeftHanded) ?? false
        reminderHour = try c.decodeIfPresent(Int.self, forKey: .reminderHour)
        checksStrokes = try c.decodeIfPresent(Bool.self, forKey: .checksStrokes) ?? false
    }
}

extension Guitar {
    enum CodingKeys: String, CodingKey {
        case id, name, tuning, referenceHz, capo, sensitivityGate, latencyOffset, lastTuned, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try c.decodeIfPresent(String.self, forKey: .name) ?? "Guitar")
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        tuning = try c.decodeIfPresent(Tuning.self, forKey: .tuning) ?? .standard
        referenceHz = try c.decodeIfPresent(Double.self, forKey: .referenceHz) ?? 440
        capo = try c.decodeIfPresent(Int.self, forKey: .capo) ?? 0
        sensitivityGate = try c.decodeIfPresent(Double.self, forKey: .sensitivityGate) ?? 0.004
        latencyOffset = try c.decodeIfPresent(Double.self, forKey: .latencyOffset) ?? 0
        lastTuned = try c.decodeIfPresent(Date.self, forKey: .lastTuned)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
    }
}

extension PracticeData {
    /// Saves a game score; returns true for a new best.
    @discardableResult
    mutating func recordGame(_ id: String, score: Int) -> Bool {
        guard score > (gameBests[id] ?? 0) else { return false }
        gameBests[id] = score
        return true
    }
}
