import SwiftUI

/// Today: streak, today's minutes against the goal, the next lesson, and quick actions.
struct TodayView: View {
    @EnvironmentObject private var app: AppModel
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.spaceMD) {
                    let stats = app.stats
                    let minutes = stats.minutes(on: Date())
                    let goal = Double(app.data.profile.dailyGoalMinutes)
                    HStack(spacing: DesignTokens.spaceSM) {
                        StatTile(title: "Streak", value: "\(stats.streak(now: Date())) d", symbol: "flame.fill", tint: .orange)
                        StatTile(title: "Today", value: "\(Int(minutes.rounded()))/\(Int(goal)) min", symbol: "clock.fill")
                    }
                    ProgressView(value: min(minutes, goal), total: goal)
                        .tint(minutes >= goal ? DesignTokens.right : DesignTokens.accent)
                        .accessibilityLabel("Daily goal")

                    if let next = app.data.nextLesson {
                        NextLessonCard(lesson: next)
                    }
                    Button {
                        app.start(DailySession.build(data: app.data, guitar: app.guitar))
                    } label: {
                        Label("Today's session — warm-up, lesson, trouble spots, a song", systemImage: "list.bullet.clipboard")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered).controlSize(.large)

                    Text("Quick start").font(.headline).padding(.top, DesignTokens.spaceSM)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: DesignTokens.spaceSM) {
                        QuickTile(title: "Tune up", symbol: "tuningfork") { app.selectedTab = .tuner }
                        QuickTile(title: "Free play", symbol: "waveform") { app.selectedTab = .practice }
                        if let lesson = Curriculum.lesson(id: "meet-tune") {
                            QuickTile(title: "Guided tune-up", symbol: "checklist") { app.start(lesson) }
                        }
                        QuickTile(title: "Chord changes", symbol: "arrow.left.arrow.right") {
                            if let l = Curriculum.lesson(id: "change-g-c") { app.start(l) }
                        }
                    }

                    if app.data.placement == nil {
                        Button {
                            app.benchmark = .init(experienced: false, allowLowering: false)
                        } label: {
                            Label("Find my level", systemImage: "gauge.with.dots.needle.33percent").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered).controlSize(.large)
                    }
                }
                .padding(DesignTokens.spaceMD)
                .readableWidth()
            }
            .background(DesignTokens.groupedBackground)
            .navigationTitle("Today")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { GuitarSwitcher() }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showingSettings = true }
                }
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
        }
    }
}

struct NextLessonCard: View {
    @EnvironmentObject private var app: AppModel
    var lesson: Lesson

    var body: some View {
        let track = Curriculum.track(containing: lesson.id)
        VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
            Text("Up next").font(.caption).foregroundStyle(.secondary)
            Text(lesson.title).font(DesignTokens.TypeStyle.title)
            Text("\(track?.title ?? "") · about \(lesson.minutes) min").font(.subheadline).foregroundStyle(.secondary)
            Text(lesson.summary)
            Button { app.start(lesson) } label: {
                Label("Start", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .gmCard()
    }
}

struct QuickTile: View {
    var title: String
    var symbol: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: DesignTokens.spaceXS) {
                Image(systemName: symbol).font(.title2).foregroundStyle(DesignTokens.accent)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
            }
            .gmCard()
        }
        .buttonStyle(.plain)
    }
}
