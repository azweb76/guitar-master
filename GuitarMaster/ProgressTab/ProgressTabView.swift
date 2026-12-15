import Charts
import SwiftUI

/// Progress: per-guitar filter, practice calendar, minutes, accuracy by track, chord changes,
/// records, game bests, trouble spots and level.
struct ProgressTabView: View {
    @EnvironmentObject private var app: AppModel
    @State private var guitarFilter: UUID?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.spaceMD) {
                    let sessions = guitarFilter.map { id in app.data.sessions.filter { $0.guitarID == id } } ?? app.data.sessions
                    let stats = PracticeStats(sessions: sessions)
                    let insights = ProgressInsights(sessions: sessions)
                    let records = insights.records

                    if app.data.guitars.count > 1 {
                        Picker("Guitar", selection: $guitarFilter) {
                            Text("All guitars").tag(UUID?.none)
                            ForEach(app.data.guitars) { Text($0.name).tag(UUID?.some($0.id)) }
                        }
                        .pickerStyle(.segmented)
                    }

                    HStack(spacing: DesignTokens.spaceSM) {
                        StatTile(title: "Streak", value: "\(app.stats.streak(now: Date())) d", symbol: "flame.fill", tint: .orange)
                        StatTile(title: "Goal days", value: "\(stats.goalDays(goalMinutes: app.data.profile.dailyGoalMinutes, days: 7, now: Date()))/7", symbol: "target")
                        StatTile(title: "Lessons", value: "\(app.data.lessons.values.filter(\.completed).count)", symbol: "checkmark.seal")
                    }

                    VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
                        Text("Last 12 weeks").font(.headline)
                        PracticeCalendar(weeks: insights.calendarMinutes(weeks: 12, now: Date()), goal: Double(app.data.profile.dailyGoalMinutes))
                    }
                    .gmCard()

                    chartCard("Minutes, last 14 days") {
                        Chart(stats.minutesByDay(days: 14, now: Date())) { d in
                            BarMark(x: .value("Day", d.day, unit: .day), y: .value("Minutes", d.minutes))
                                .foregroundStyle(d.minutes >= Double(app.data.profile.dailyGoalMinutes) ? DesignTokens.right : DesignTokens.accent)
                        }
                        .chartXAxis { AxisMarks(values: .stride(by: .day, count: 2)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
                    }

                    let series = ["notes", "chords", "strum", "songs"].flatMap { id in
                        stats.accuracy(trackID: id).map { (Curriculum.track(id: id)?.title ?? id, $0) }
                    }
                    if !series.isEmpty {
                        chartCard("Accuracy by track") {
                            Chart(Array(series.enumerated()), id: \.offset) { _, item in
                                LineMark(x: .value("Date", item.1.date), y: .value("Right", item.1.value * 100))
                                    .foregroundStyle(by: .value("Track", item.0))
                                    .symbol(by: .value("Track", item.0))
                            }
                            .chartYScale(domain: 0...100)
                        }
                    }

                    if !stats.chordChangeRate.isEmpty {
                        chartCard("Chord changes per minute") {
                            Chart(stats.chordChangeRate) { p in
                                LineMark(x: .value("Date", p.date), y: .value("Changes", p.value))
                                PointMark(x: .value("Date", p.date), y: .value("Changes", p.value))
                            }
                        }
                    }

                    let misses = insights.chordMisses(now: Date())
                    if !misses.isEmpty {
                        chartCard("Chord misses, last 30 days") {
                            Chart(misses, id: \.chord) { m in
                                BarMark(x: .value("Misses", m.misses), y: .value("Chord", m.chord))
                                    .foregroundStyle(DesignTokens.close)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
                        Text("Records").font(.headline)
                        LabeledContent("Total practice", value: Self.duration(minutes: records.totalMinutes))
                        LabeledContent("Longest streak", value: "\(records.longestStreak) days")
                        LabeledContent("Lessons played", value: "\(records.lessonsPlayed)")
                        if let best = records.bestChangesPerMinute {
                            LabeledContent("Fastest chord changes", value: "\(Int(best.rounded()))/min")
                        }
                        if let notes = app.data.gameBests[Games.noteFinderID] {
                            LabeledContent("Note finder best", value: "\(notes)")
                        }
                        ForEach(Games.speedRunPairs, id: \.0) { a, b in
                            if let best = app.data.gameBests[Games.speedRunID(a, b)] {
                                LabeledContent("\(a) ↔ \(b) best", value: "\(best)")
                            }
                        }
                    }
                    .font(.subheadline)
                    .gmCard()

                    TroubleSpotsCard()

                    VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
                        Text("Level").font(.headline)
                        if let p = app.data.placement {
                            Text("Placed at \(p.title)").foregroundStyle(.secondary)
                        } else {
                            Text("Not measured yet").foregroundStyle(.secondary)
                        }
                        Button("Retake the benchmark") { app.benchmark = .init(experienced: false, allowLowering: false) }
                    }
                    .gmCard()

                    if app.data.sessions.isEmpty {
                        Text("Finish a lesson or tune up and your practice shows here.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(DesignTokens.spaceMD)
                .readableWidth()
            }
            .background(DesignTokens.groupedBackground)
            .navigationTitle("Progress")
        }
    }

    static func duration(minutes: Double) -> String {
        let m = Int(minutes.rounded())
        return m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min"
    }

    private func chartCard<C: View>(_ title: String, @ViewBuilder _ chart: () -> C) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
            Text(title).font(.headline)
            chart().frame(height: 180)
        }
        .gmCard()
    }
}

/// Weeks as columns, days as rows; shade by minutes, green when the goal was met.
struct PracticeCalendar: View {
    var weeks: [[Double]]
    var goal: Double

    var body: some View {
        HStack(spacing: 4) {
            ForEach(weeks.indices, id: \.self) { w in
                VStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { d in
                        let m = weeks[w][d]
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(color(m))
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Practice calendar: \(weeks.flatMap { $0 }.filter { $0 > 0 }.count) days practised in 12 weeks")
    }

    private func color(_ minutes: Double) -> Color {
        if minutes < 0 { return .clear }
        if minutes == 0 { return Color.secondary.opacity(0.12) }
        if minutes >= goal { return DesignTokens.right }
        return DesignTokens.accent.opacity(0.25 + 0.6 * min(1, minutes / max(goal, 1)))
    }
}
