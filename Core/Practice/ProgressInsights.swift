import Foundation

/// Richer Progress (Phase 2): per-guitar filtering, a practice calendar, and personal records.
struct ProgressInsights: Sendable {
    var sessions: [PracticeSession]
    var calendar = Calendar.current

    /// Sessions on one guitar (nil = all).
    func filtered(guitarID: UUID?) -> ProgressInsights {
        guard let guitarID else { return self }
        return ProgressInsights(sessions: sessions.filter { $0.guitarID == guitarID }, calendar: calendar)
    }

    /// Minutes per day for the last `weeks` whole weeks (oldest first), for a calendar grid.
    func calendarMinutes(weeks: Int, now: Date) -> [[Double]] {
        let today = calendar.startOfDay(for: now)
        let weekday = calendar.component(.weekday, from: today) - calendar.firstWeekday
        let lastWeekStart = calendar.date(byAdding: .day, value: -((weekday + 7) % 7), to: today)!
        var byDay: [Date: Double] = [:]
        for s in sessions { byDay[calendar.startOfDay(for: s.date), default: 0] += s.seconds / 60 }
        return (0..<weeks).reversed().map { w in
            let start = calendar.date(byAdding: .day, value: -7 * w, to: lastWeekStart)!
            return (0..<7).map { d in
                let day = calendar.date(byAdding: .day, value: d, to: start)!
                return day > today ? -1 : byDay[day] ?? 0
            }
        }
    }

    struct Records: Equatable, Sendable {
        var totalMinutes: Double
        var longestStreak: Int
        var bestChangesPerMinute: Double?
        var lessonsPlayed: Int
    }

    var records: Records {
        let days = Set(sessions.filter { $0.seconds >= 30 }.map { calendar.startOfDay(for: $0.date) }).sorted()
        var longest = 0, run = 0
        var previous: Date?
        for day in days {
            if let previous, let gap = calendar.dateComponents([.day], from: previous, to: day).day, gap <= 2 { run += 1 } else { run = 1 }
            longest = max(longest, run)
            previous = day
        }
        return Records(totalMinutes: sessions.reduce(0) { $0 + $1.seconds } / 60,
                       longestStreak: longest,
                       bestChangesPerMinute: sessions.compactMap(\.chordChangesPerMinute).max(),
                       lessonsPlayed: sessions.filter { $0.lessonID != nil }.count)
    }

    /// Accuracy per chord from chord lessons: how often each chord was a mistake target vs played.
    func chordMisses(days: Int = 30, now: Date) -> [(chord: String, misses: Int)] {
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        var counts: [String: Int] = [:]
        for s in sessions where s.date >= cutoff {
            for m in s.mistakes {
                if case .chord(let name)? = TroubleSpots.parse(m)?.wanted { counts[name, default: 0] += 1 }
            }
        }
        return counts.map { ($0.key, $0.value) }.sorted { ($0.misses, $1.chord) > ($1.misses, $0.chord) }
    }
}
