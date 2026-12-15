import SwiftUI

/// Lesson screen (design §4): one target, one big name, one primary action; metronome and
/// next-up in a bottom bar. Steps advance by themselves when you play the right thing.
struct LessonView: View {
    @StateObject private var model: LessonModel
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    var showsResult = true
    var onFinish: (LessonResult, Double) -> Void

    init(lesson: Lesson, guitar: Guitar, showsResult: Bool = true, checksStrokes: Bool = false,
         onFinish: @escaping (LessonResult, Double) -> Void) {
        _model = StateObject(wrappedValue: LessonModel(lesson: lesson, guitar: guitar, checksStrokes: checksStrokes))
        self.showsResult = showsResult
        self.onFinish = onFinish
    }

    @State private var finished: (LessonResult, Double)?
    @State private var bestBefore: Int?
    @State private var activity = PracticeActivityController()

    var body: some View {
        NavigationStack {
            Group {
                if let finished, showsResult {
                    LessonResultView(lesson: model.lesson, result: finished.0, score: model.lesson.isGame ? model.score : nil,
                                     best: bestBefore, onAgain: nil) { dismiss() }
                } else {
                    playing
                }
            }
            .background(DesignTokens.groupedBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if finished == nil {
                        Button("Close", systemImage: "xmark") { model.stop(); dismiss() }
                            .labelStyle(.iconOnly)
                    }
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 2) {
                        Text(model.lesson.title).font(.headline)
                        if finished == nil {
                            if let remaining = model.remaining {
                                Text("\(Int(remaining.rounded(.up)))s · \(model.score)")
                                    .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                                    .accessibilityLabel("\(Int(remaining)) seconds left, score \(model.score)")
                            } else {
                                ProgressView(value: model.engine.progress).frame(width: 140)
                            }
                        }
                    }
                }
            }
        }
        .task {
            await model.start()
            activity.start(lesson: model.lesson, state: activityState)
        }
        .onDisappear { model.stop(); activity.end() }
        .onChange(of: model.engine.stepIndex) { _, _ in activity.update(activityState) }
        .onChange(of: model.timeUp) { _, up in if up { finish() } }
        .onChange(of: model.engine.isFinished) { _, done in if done { finish() } }
    }

    private func finish() {
        guard finished == nil else { return }
        model.stop()
        activity.end()
        var result = (model.engine.result, model.elapsed)
        if model.lesson.isGame { result.0.score = model.score }
        bestBefore = app.data.gameBests[model.lesson.id]
        onFinish(result.0, result.1)
        withAnimation { finished = result }
    }

    private var activityState: PracticeActivityAttributes.ContentState {
        .init(step: min(model.engine.stepIndex + 1, model.lesson.steps.count), steps: model.lesson.steps.count,
              target: PracticeActivityController.target(for: model.engine.currentStep), bpm: model.engine.currentBPM.map { Int($0) })
    }

    private var playing: some View {
        VStack(spacing: DesignTokens.spaceLG) {
            if let error = model.error {
                ContentUnavailableView("Can't listen", systemImage: "mic.slash", description: Text(error))
            } else if let step = model.engine.currentStep {
                ScrollView {
                    StepTargetView(step: step, model: model, leftHanded: app.data.profile.isLeftHanded)
                        .padding(DesignTokens.spaceMD)
                        .readableWidth()
                }
                .scrollBounceBehavior(.basedOnSize)
                if case .info = step {} else { FeedbackBanner(feedback: model.feedback) }
            }
            Spacer(minLength: 0)
        }
        .safeAreaInset(edge: .bottom) { bottomBar }
    }

    @ViewBuilder private var bottomBar: some View {
        if let step = model.engine.currentStep {
            HStack(spacing: DesignTokens.spaceMD) {
                switch step {
                case .info:
                    Button { model.continueInfo() } label: {
                        Text("Continue").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                default:
                    if step.isTimed {
                        if model.timedState == .idle {
                            Button { model.startTimed() } label: {
                                Label("Start", systemImage: "play.fill").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                        } else {
                            BeatIndicator(beat: model.beat, countingIn: model.timedState == .countingIn)
                            Spacer()
                            if model.timedState == .countingIn, let b = model.beat, b < 0 {
                                Text("\(-b)").font(DesignTokens.TypeStyle.bigNumber(28)).monospacedDigit()
                            }
                        }
                        if let bpm = model.engine.currentBPM {
                            Label("\(Int(bpm))", systemImage: "metronome").font(.subheadline).foregroundStyle(.secondary)
                        }
                    } else {
                        Label(model.isSimulated ? "Simulated guitar" : "Play when ready", systemImage: "ear")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                    }
                    if model.canDemo, model.timedState == .idle {
                        Button("Hear it", systemImage: "speaker.wave.2") { model.playDemo() }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.bordered)
                            .accessibilityLabel("Hear it")
                    }
                    Button("Skip") { model.skip() }
                        .buttonStyle(.bordered)
                        .accessibilityHint("Moves on without counting this one")
                }
            }
            .padding(DesignTokens.spaceMD)
            .background(.regularMaterial)
        }
    }
}

/// What the current step asks for.
struct StepTargetView: View {
    var step: LessonStep
    @ObservedObject var model: LessonModel
    var leftHanded: Bool

    var body: some View {
        VStack(spacing: DesignTokens.spaceLG) {
            switch step {
            case .info(let title, let body, let symbol):
                Image(systemName: symbol).font(.system(size: 64)).foregroundStyle(DesignTokens.accent).padding(.top, DesignTokens.spaceXL)
                Text(title).font(DesignTokens.TypeStyle.hero).multilineTextAlignment(.center)
                Text(body).font(.title3).multilineTextAlignment(.center).foregroundStyle(.secondary)

            case .pluckAny(let prompt):
                Image(systemName: "hand.point.up.left.fill").font(.system(size: 64)).foregroundStyle(DesignTokens.accent).padding(.top, DesignTokens.spaceXL)
                Text(prompt).font(DesignTokens.TypeStyle.hero).multilineTextAlignment(.center)

            case .note(let midi, let position, let prompt):
                if let prompt { Text(prompt).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                Text(Pitch.name(midi: midi, withOctave: false))
                    .font(DesignTokens.TypeStyle.bigNumber(96))
                    .accessibilityLabel("Play \(Pitch.name(midi: midi, withOctave: false))")
                if let position {
                    Text(position.label).font(.headline)
                    FretboardView(marks: [position], guitar: model.guitar, leftHanded: leftHanded).gmCard()
                }
                heard

            case .chord(let name, let prompt):
                if let prompt { Text(prompt).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                if let shape = ChordShape.named(name, on: model.guitar.tuning) {
                    ChordDiagramView(shape: shape, leftHanded: leftHanded).gmCard().frame(maxWidth: 260)
                }

            case .melody(let title, let notes, _):
                Text(title).font(.title3).foregroundStyle(.secondary)
                let i = min(model.engine.melodyIndex, notes.count - 1)
                Text(Pitch.name(midi: notes[i].midi, withOctave: false)).font(DesignTokens.TypeStyle.bigNumber(80))
                if let p = notes[i].position { Text(p.label).font(.headline) }
                TabStaffView(items: notes.enumerated().compactMap { j, n in
                    n.position.map { .init(position: $0, isCurrent: j == model.engine.melodyIndex, isDone: j < model.engine.melodyIndex) }
                }).gmCard()
                if let p = notes[i].position {
                    FretboardView(marks: [p], guitar: model.guitar, leftHanded: leftHanded).gmCard()
                }

            case .chordChanges, .strumming:
                gridTarget

            case .tuneUp(let tolerance):
                TuneUpTarget(guitar: model.guitar, tuned: model.engine.tunedStrings, heard: model.heardNote, cents: model.heardCents, tolerance: tolerance)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var heard: some View {
        HStack {
            Text("Hearing").foregroundStyle(.secondary)
            Text(model.heardNote ?? "—").monospacedDigit().fontWeight(.semibold)
        }
        .font(.subheadline)
    }

    @ViewBuilder private var gridTarget: some View {
        let beat = max(0, model.beat ?? 0)
        let current = model.engine.chord(atBeat: beat) ?? ""
        let next = model.engine.chord(atBeat: beat + 4)
        if case .strumming(let pattern, _, _) = step {
            Text(pattern.name).font(.title3).foregroundStyle(.secondary)
            StrumPatternView(pattern: pattern, beat: model.timedState == .playing ? model.beat : nil)
        } else {
            Text("One strum per beat").font(.title3).foregroundStyle(.secondary)
        }
        HStack(alignment: .top, spacing: DesignTokens.spaceLG) {
            if let shape = ChordShape.named(current, on: model.guitar.tuning) {
                ChordDiagramView(shape: shape, leftHanded: leftHanded).gmCard().frame(maxWidth: 220)
            }
            if let next, next != current, let shape = ChordShape.named(next, on: model.guitar.tuning) {
                VStack {
                    Text("Next").font(.caption).foregroundStyle(.secondary)
                    ChordDiagramView(shape: shape, leftHanded: leftHanded, compact: true)
                    Text(next).font(.headline)
                }
                .opacity(0.7)
            }
        }
    }
}

/// D D U U D U arrows with the current eighth lit.
struct StrumPatternView: View {
    var pattern: StrumPattern
    /// Current beat (quarter notes) while playing.
    var beat: Int?

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(pattern.slots.enumerated()), id: \.offset) { i, stroke in
                VStack(spacing: 2) {
                    Image(systemName: stroke == .down ? "arrow.down" : stroke == .up ? "arrow.up" : "circle.dotted")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(stroke == nil ? Color.secondary.opacity(0.4) : (beat.map { ($0 % 4) * 2 == i || ($0 % 4) * 2 + 1 == i } ?? false) ? DesignTokens.accent : .primary)
                    Text(i % 2 == 0 ? "\(i / 2 + 1)" : "&").font(.caption2).foregroundStyle(.secondary)
                }
                .frame(width: 30)
            }
        }
        .gmCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pattern \(pattern.label)")
    }
}

/// Six strings with tuned checkmarks and a live needle.
struct TuneUpTarget: View {
    var guitar: Guitar
    var tuned: Set<Int>
    var heard: String?
    var cents: Double
    var tolerance: Double

    var body: some View {
        VStack(spacing: DesignTokens.spaceLG) {
            Text(heard ?? "Play a string").font(DesignTokens.TypeStyle.bigNumber(heard == nil ? 34 : 72))
            CentsNeedle(cents: heard == nil ? nil : cents, tolerance: tolerance)
            HStack(spacing: DesignTokens.spaceSM) {
                ForEach(guitar.tuning.strings.indices, id: \.self) { s in
                    VStack(spacing: 4) {
                        Image(systemName: tuned.contains(s) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(tuned.contains(s) ? DesignTokens.right : .secondary)
                        Text(Pitch.name(midi: guitar.midi(string: s, fret: 0), withOctave: false)).font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .gmCard()
        }
    }
}
