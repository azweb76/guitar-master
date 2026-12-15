import Charts
import SwiftUI

/// Progress: minutes per day, accuracy by track, chord changes per minute, placement history.
struct ProgressTabView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.spaceMD) {
                    let stats = app.stats
                    HStack(spacing: DesignTokens.spaceSM) {
                        StatTile(title: "Streak", value: "\(stats.streak(now: Date())) d", symbol: "flame.fill", tint: .orange)
                        StatTile(title: "Goal days (7)", value: "\(stats.goalDays(goalMinutes: app.data.profile.dailyGoalMinutes, days: 7, now: Date()))", symbol: "target")
                        StatTile(title: "Lessons", value: "\(app.data.lessons.values.filter(\.completed).count)", symbol: "checkmark.seal")
                    }

                    chartCard("Minutes, last 14 days") {
                        Chart(stats.minutesByDay(days: 14, now: Date())) { d in
                            BarMark(x: .value("Day", d.day, unit: .day), y: .value("Minutes", d.minutes))
                                .foregroundStyle(d.minutes >= Double(app.data.profile.dailyGoalMinutes) ? DesignTokens.right : DesignTokens.accent)
                        }
                        .chartXAxis { AxisMarks(values: .stride(by: .day, count: 2)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
                    }

                    let series = ["notes", "chords", "strum"].flatMap { id in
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
            }
            .background(DesignTokens.groupedBackground)
            .navigationTitle("Progress")
        }
    }

    private func chartCard<C: View>(_ title: String, @ViewBuilder _ chart: () -> C) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
            Text(title).font(.headline)
            chart().frame(height: 180)
        }
        .gmCard()
    }
}
