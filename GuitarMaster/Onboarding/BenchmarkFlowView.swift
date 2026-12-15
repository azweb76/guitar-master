import SwiftUI

/// Adaptive placement benchmark (design §3.2). Each level: intro → play → next. One retry before
/// placing; "I haven't learned this yet" places you right away. Never "failed".
struct BenchmarkFlowView: View {
    @EnvironmentObject private var app: AppModel
    var request: AppModel.BenchmarkRequest
    var onClose: () -> Void

    @State private var run: Placement.Run
    @State private var playing = false
    @State private var lastPassed: Bool?
    @State private var attempt = 0

    init(request: AppModel.BenchmarkRequest, onClose: @escaping () -> Void) {
        self.request = request
        self.onClose = onClose
        _run = State(initialValue: request.experienced ? .experienced : Placement.Run())
    }

    private var level: Placement.Level { Placement.levels[run.level] }

    var body: some View {
        Group {
            if let outcome = run.placement {
                result(outcome)
            } else if playing {
                LessonView(lesson: level.lesson, guitar: app.guitar, showsResult: false) { result, _ in
                    let passed = Placement.passed(result, level: level)
                    lastPassed = passed
                    run.record(passed: passed, score: result.pitchAccuracy)
                    attempt += 1
                    playing = false
                }
                .id(attempt)
            } else {
                intro
            }
        }
        .onChange(of: run.placement) { _, outcome in
            if let outcome { app.applyPlacement(outcome, allowLowering: request.allowLowering) }
        }
    }

    private var intro: some View {
        NavigationStack {
            VStack(spacing: DesignTokens.spaceLG) {
                Spacer()
                Text("Level \(level.id) of \(Placement.levels.count - 1)").font(.headline).foregroundStyle(.secondary)
                Text(level.title).font(DesignTokens.TypeStyle.hero).multilineTextAlignment(.center)
                Text(level.instruction).font(.title3).multilineTextAlignment(.center).foregroundStyle(.secondary)
                if let lastPassed {
                    Label(lastPassed ? "Passed — here's the next one." : run.retried ? "Let's try that once more." : "Let's try an easier one.",
                          systemImage: lastPassed ? "checkmark.circle.fill" : "arrow.clockwise")
                        .foregroundStyle(lastPassed ? DesignTokens.right : DesignTokens.close)
                }
                ProgressView(value: Double(run.level), total: Double(Placement.levels.count - 1)).padding(.horizontal, DesignTokens.spaceXL)
                Spacer()
                Button { playing = true } label: { Text("Start").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                Button("I haven't learned this yet") { run.notYet() }
            }
            .padding(DesignTokens.spaceMD)
            .background(DesignTokens.groupedBackground)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { onClose() } }
            }
        }
    }

    private func result(_ outcome: Placement.Outcome) -> some View {
        VStack(spacing: DesignTokens.spaceLG) {
            Spacer()
            Image(systemName: "flag.checkered").font(.system(size: 64)).foregroundStyle(DesignTokens.accent)
            Text(outcome.message).font(DesignTokens.TypeStyle.title).multilineTextAlignment(.center)
            if let lesson = Curriculum.lesson(id: outcome.lessonID) {
                Text("First lesson: \(lesson.title)").foregroundStyle(.secondary)
            }
            Text("Earlier lessons stay open if you want a refresher. You can retake this any time from Progress.")
                .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
            Spacer()
            Button { onClose() } label: { Text("Start learning").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding(DesignTokens.spaceMD)
        .background(DesignTokens.groupedBackground)
    }
}
