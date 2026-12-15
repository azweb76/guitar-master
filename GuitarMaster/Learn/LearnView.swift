import SwiftUI

/// Learn tab: tracks → units → lessons, with locks, ticks and best scores.
struct LearnView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        NavigationStack {
            List {
                ForEach(Curriculum.allTracks) { track in
                    NavigationLink(value: track.id) {
                        TrackRow(track: track)
                    }
                }
            }
            .navigationTitle("Learn")
            .navigationDestination(for: String.self) { id in
                if let track = Curriculum.track(id: id) { TrackView(track: track) }
            }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { GuitarSwitcher() } }
        }
    }
}

struct TrackRow: View {
    @EnvironmentObject private var app: AppModel
    var track: Track

    var body: some View {
        let done = track.lessons.filter { app.progress(for: $0)?.completed == true }.count
        HStack(spacing: DesignTokens.spaceMD) {
            Image(systemName: track.symbol)
                .font(.title2).foregroundStyle(DesignTokens.accent)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).font(.headline)
                Text(track.subtitle).font(.subheadline).foregroundStyle(.secondary)
                ProgressView(value: Double(done), total: Double(max(1, track.lessons.count)))
                    .tint(done == track.lessons.count ? DesignTokens.right : DesignTokens.accent)
            }
            Text("\(done)/\(track.lessons.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.vertical, DesignTokens.spaceXXS)
    }
}

struct TrackView: View {
    @EnvironmentObject private var app: AppModel
    var track: Track

    var body: some View {
        List {
            ForEach(track.units) { unit in
                Section(unit.title) {
                    ForEach(unit.lessons) { lesson in
                        LessonRow(lesson: lesson)
                    }
                }
            }
        }
        .navigationTitle(track.title)
    }
}

struct LessonRow: View {
    @EnvironmentObject private var app: AppModel
    var lesson: Lesson

    var body: some View {
        let progress = app.progress(for: lesson)
        let unlocked = app.isUnlocked(lesson)
        Button {
            app.start(lesson)
        } label: {
            HStack(spacing: DesignTokens.spaceMD) {
                Image(systemName: progress?.completed == true ? "checkmark.circle.fill" : unlocked ? "circle" : "lock.fill")
                    .foregroundStyle(progress?.completed == true ? DesignTokens.right : .secondary)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(lesson.title).foregroundStyle(unlocked ? .primary : .secondary)
                    Text(lesson.summary).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if let p = progress, p.attempts > 0 {
                    Text("\(Int((p.bestPitch * 100).rounded()))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }
        .disabled(!unlocked)
        .accessibilityHint(unlocked ? "Starts the lesson" : "Locked until you finish the lesson before it")
    }
}
