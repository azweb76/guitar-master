import SwiftUI

/// After a lesson: scores, the mistakes worth fixing, and what's next.
struct LessonResultView: View {
    var lesson: Lesson
    var result: LessonResult
    var onAgain: (() -> Void)?
    var onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: DesignTokens.spaceLG) {
                Image(systemName: result.isCleanPass ? "star.circle.fill" : "arrow.clockwise.circle.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(result.isCleanPass ? DesignTokens.right : DesignTokens.close)
                    .padding(.top, DesignTokens.spaceXL)
                Text(result.isCleanPass ? "Nice work" : "Good practice")
                    .font(DesignTokens.TypeStyle.hero)
                Text(result.isCleanPass ? "\(lesson.title) is done. The next lesson is open." : "Play it again to unlock the next lesson — 80% of notes or chords right.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)

                HStack(spacing: DesignTokens.spaceSM) {
                    StatTile(title: "Right", value: percent(result.pitchAccuracy), symbol: "checkmark")
                    if let t = result.timingScore { StatTile(title: "On time", value: percent(t), symbol: "metronome") }
                    if let c = result.chordChangesPerMinute { StatTile(title: "Changes", value: "\(Int(c.rounded()))/min", symbol: "arrow.left.arrow.right") }
                }

                let mistakes = Self.topMistakes(result.mistakes)
                if !mistakes.isEmpty {
                    VStack(alignment: .leading, spacing: DesignTokens.spaceXS) {
                        Text("Worth another look").font(.headline)
                        ForEach(mistakes, id: \.0) { text, count in
                            HStack {
                                Text(text)
                                Spacer()
                                if count > 1 { Text("×\(count)").foregroundStyle(.secondary) }
                            }
                            .font(.subheadline)
                        }
                    }
                    .gmCard()
                }
            }
            .padding(DesignTokens.spaceMD)
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                if let onAgain { Button("Again", action: onAgain).buttonStyle(.bordered).controlSize(.large) }
                Button { onDone() } label: { Text("Done").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            }
            .padding(DesignTokens.spaceMD)
            .background(.regularMaterial)
        }
    }

    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    static func topMistakes(_ mistakes: [String], limit: Int = 3) -> [(String, Int)] {
        Dictionary(grouping: mistakes, by: { $0 }).map { ($0.key, $0.value.count) }
            .sorted { ($0.1, $1.0) > ($1.1, $0.0) }
            .prefix(limit).map { $0 }
    }
}
