import SwiftUI

/// Phase 0 listening spike: everything the go/no-go needs on one screen (plan §Phase 0).
struct ListeningSpikeView: View {
    @StateObject private var model = ListeningSpikeModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.spaceMD) {
                    sourceCard
                    noteCard
                    chordCard
                    timingCard
                    if model.canUseSpeaker { metronomeCard }
                    fixturesCard
                }
                .padding(DesignTokens.spaceMD)
            }
            .background(DesignTokens.groupedBackground)
            .navigationTitle("Listening spike")
        }
    }

    // MARK: Source

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
            HStack {
                Picker("Source", selection: $model.sourceKind) {
                    Text("Mic").tag(ListeningSpikeModel.SourceKind.microphone)
                    Text("Mock").tag(ListeningSpikeModel.SourceKind.mock)
                    if case .fixture(let url) = model.sourceKind {
                        Text(url.deletingPathExtension().lastPathComponent).tag(model.sourceKind)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(model.isListening)
            }
            Button {
                Task { await model.toggleListening() }
            } label: {
                Label(model.isListening ? "Stop listening" : "Start listening",
                      systemImage: model.isListening ? "stop.fill" : "waveform")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            if model.isListening {
                LevelMeter(db: model.levelDB, gateDB: 20 * log10(model.gate))
                Text(model.inputDescription).font(.caption).foregroundStyle(.secondary)
            }
            if let warning = model.routeWarning {
                Label(warning, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(DesignTokens.close)
            }
            if let error = model.error {
                Label(error, systemImage: "xmark.octagon").font(.footnote).foregroundStyle(DesignTokens.wrong)
            }
            VStack(alignment: .leading, spacing: DesignTokens.spaceXXS) {
                Text("Sensitivity gate \(Int(20 * log10(model.gate))) dB").font(.caption).foregroundStyle(.secondary)
                Slider(value: Binding(get: { log10(model.gate) }, set: { model.gate = pow(10, $0) }), in: -3.5 ... -1.5)
            }
        }
        .gmCard()
    }

    // MARK: Note

    private var noteCard: some View {
        VStack(spacing: DesignTokens.spaceSM) {
            Text(model.noteName ?? "–")
                .font(DesignTokens.TypeStyle.bigNumber(72))
                .monospacedDigit()
                .foregroundStyle(model.noteName == nil ? .secondary : .primary)
                .frame(maxWidth: .infinity)
                .contentTransition(.numericText())
            CentsMeter(cents: model.noteName == nil ? nil : model.cents)
            if model.noteName != nil {
                Text(String(format: "%.1f Hz · %+.0f cents · clarity %.2f", model.frequency, model.cents, model.clarity))
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .gmCard()
    }

    // MARK: Chord

    private var chordCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
            HStack {
                Text("Chord").font(DesignTokens.TypeStyle.title)
                Spacer()
                Picker("Expect", selection: $model.expectedChord) {
                    Text("Any").tag(ChordShape?.none)
                    ForEach(ChordShape.openChords) { Text("Expect \($0.name)").tag(ChordShape?.some($0)) }
                }
            }
            HStack(alignment: .firstTextBaseline) {
                Text(model.heardChord ?? "–")
                    .font(DesignTokens.TypeStyle.bigNumber(48))
                    .foregroundStyle(model.heardChord == nil ? .secondary : .primary)
                Spacer()
                if let verdict = model.verdict { VerdictBadge(verdict: verdict) }
            }
            if !model.verdictDetail.isEmpty {
                Text(model.verdictDetail).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            Text("Strum once and let it ring.").font(.footnote).foregroundStyle(.secondary)
        }
        .gmCard()
    }

    // MARK: Timing

    private var timingCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
            Text("Timing").font(DesignTokens.TypeStyle.title)
            LabeledContent("Plucks detected", value: "\(model.onsetCount)")
            LabeledContent("Feedback delay", value: model.feedbackDelayMs.map { String(format: "%.0f ms", $0) } ?? "–")
            if model.canUseSpeaker {
                LabeledContent("Click round trip", value: model.roundTripSummary ?? "–")
                Button(model.isMeasuringLatency ? "Listening for clicks…" : "Measure latency (5 clicks)") { model.measureLatency() }
                    .disabled(model.isMeasuringLatency)
                Text("Hold still and stay quiet while it clicks.").font(.footnote).foregroundStyle(.secondary)
            }
            if !model.recentNotes.isEmpty {
                Divider()
                ForEach(model.recentNotes) { note in
                    HStack {
                        Text(note.name).font(.body.monospacedDigit().weight(.semibold))
                        Text(String(format: "%+.0f¢", note.cents)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "@ %.2f s", note.onsetTime)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        if let d = note.delayMs { Text(String(format: "%.0f ms", d)).font(.caption.monospacedDigit()) }
                    }
                }
            }
        }
        .gmCard()
    }

    // MARK: Metronome bleed

    private var metronomeCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
            Text("Metronome bleed").font(DesignTokens.TypeStyle.title)
            Text("Turn it on without playing. Any notes counted are the app hearing its own click.")
                .font(.footnote).foregroundStyle(.secondary)
            Stepper("\(Int(model.bpm)) BPM", value: $model.bpm, in: 40...200, step: 10).disabled(model.metronomeOn)
            Toggle("Ignore the click", isOn: $model.blankClicks)
            Button(model.metronomeOn ? "Stop metronome" : "Start metronome") { model.toggleMetronome() }
            if model.metronomeOn || model.clicksPlayed > 0 {
                LabeledContent("False notes", value: "\(model.notesDuringMetronome) in \(model.clicksPlayed) clicks")
                    .foregroundStyle(model.notesDuringMetronome == 0 ? DesignTokens.right : DesignTokens.wrong)
            }
        }
        .gmCard()
    }

    // MARK: Fixtures

    private var fixturesCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
            Text("Fixtures").font(DesignTokens.TypeStyle.title)
            if model.canUseSpeaker {
                Picker("Record", selection: $model.recordingLabel) {
                    ForEach(FixtureLabels.all, id: \.self) { Text($0).tag($0) }
                }
                Button {
                    model.toggleRecording()
                } label: {
                    Label(model.isRecording ? "Stop recording" : "Record", systemImage: model.isRecording ? "stop.circle.fill" : "record.circle")
                }
                .tint(model.isRecording ? DesignTokens.wrong : DesignTokens.accent)
                Text("Saved to Files → On My iPhone → Guitar Master → Fixtures. Recordings stay on this phone until you share them.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Start the mic to record fixtures from your guitar.").font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(model.fixtures, id: \.self) { url in
                HStack {
                    Text(url.deletingPathExtension().lastPathComponent).font(.footnote).lineLimit(1)
                    Spacer()
                    Button("Replay") {
                        model.sourceKind = .fixture(url)
                        Task { await model.start() }
                    }
                    .disabled(model.isListening)
                    ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                }
                .contextMenu { Button("Delete", role: .destructive) { model.delete(url) } }
            }
        }
        .gmCard()
    }
}

// MARK: - Pieces

private struct LevelMeter: View {
    var db: Double
    var gateDB: Double

    var body: some View {
        GeometryReader { geo in
            let fraction = max(0, min(1, (db + 70) / 70))
            let gateX = max(0, min(1, (gateDB + 70) / 70)) * geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(db >= gateDB ? DesignTokens.right : Color.secondary).frame(width: geo.size.width * fraction)
                Rectangle().fill(.primary.opacity(0.5)).frame(width: 2).offset(x: gateX)
            }
        }
        .frame(height: 8)
        .accessibilityLabel("Input level \(Int(db)) dB")
    }
}

private struct CentsMeter: View {
    var cents: Double?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                Capsule().fill(.quaternary).frame(height: 6)
                Rectangle().fill(.secondary).frame(width: 2, height: 18)
                if let cents {
                    Circle()
                        .fill(color(cents))
                        .frame(width: 16, height: 16)
                        .offset(x: CGFloat(max(-50, min(50, cents)) / 50) * (w / 2 - 8))
                        .animation(.easeOut(duration: 0.1), value: cents)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 20)
    }

    private func color(_ c: Double) -> Color {
        abs(c) <= 10 ? DesignTokens.right : abs(c) <= 25 ? DesignTokens.close : DesignTokens.wrong
    }
}

private struct VerdictBadge: View {
    var verdict: ChromaMatcher.Verdict

    var body: some View {
        let (text, color, icon): (String, Color, String) = switch verdict {
        case .right: ("Right", DesignTokens.right, "checkmark.circle.fill")
        case .close: ("Close", DesignTokens.close, "circle.lefthalf.filled")
        case .wrong: ("Not yet", DesignTokens.wrong, "xmark.circle.fill")
        }
        Label(text, systemImage: icon)
            .font(.headline)
            .foregroundStyle(color)
    }
}

#Preview {
    ListeningSpikeView()
}
