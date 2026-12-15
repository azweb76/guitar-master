import SwiftUI

/// Tuner tab: big note, needle, and the six target strings of the active guitar.
struct TunerView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = LiveListenModel(guitar: .starter)
    @State private var simulatedString = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DesignTokens.spaceLG) {
                    if let error = model.error {
                        ContentUnavailableView("Can't listen", systemImage: "mic.slash", description: Text(error))
                    }
                    let target = targetString
                    Text(model.note.map { Pitch.name(midi: $0.midi, withOctave: false) } ?? "–")
                        .font(DesignTokens.TypeStyle.bigNumber(120))
                        .foregroundStyle(inTune ? DesignTokens.right : .primary)
                        .contentTransition(.numericText())
                        .accessibilityLabel(model.note.map { "Hearing \(Pitch.name(midi: $0.midi)), \(Int($0.cents.rounded())) cents" } ?? "Play a string")
                    CentsNeedle(cents: model.note?.cents, tolerance: 5)
                    Text(instruction).font(.title3).foregroundStyle(.secondary)
                        .frame(minHeight: 28)
                    if model.frequency > 0, model.note != nil {
                        Text(String(format: "%.1f Hz", model.frequency)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    HStack(spacing: DesignTokens.spaceSM) {
                        ForEach(app.guitar.tuning.strings.indices, id: \.self) { s in
                            let midi = app.guitar.midi(string: s, fret: 0)
                            Button {
                                if AudioInput.isSimulated { pluckSimulated(s) }
                            } label: {
                                VStack(spacing: 2) {
                                    Text(Pitch.name(midi: midi, withOctave: false)).font(.title3.weight(.semibold))
                                    Text("\(Fretboard.stringNumber(s))").font(.caption2).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(target == s ? DesignTokens.accent.opacity(0.18) : DesignTokens.secondaryGroupedBackground,
                                            in: RoundedRectangle(cornerRadius: DesignTokens.cornerRadius, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("String \(Fretboard.stringNumber(s)), \(Pitch.name(midi: midi))")
                        }
                    }
                    Text("\(app.guitar.name) · \(app.guitar.tuningSummary)").font(.footnote).foregroundStyle(.secondary)
                    if AudioInput.isSimulated {
                        Text("Simulator: tap a string to hear the synth guitar slightly out of tune.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(DesignTokens.spaceMD)
            }
            .background(DesignTokens.groupedBackground)
            .navigationTitle("Tuner")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { GuitarSwitcher() } }
        }
        .task(id: app.guitar.id) {
            model.stop()
            model.guitar = app.guitar
            await model.start()
        }
        .onDisappear {
            app.recordPractice(seconds: model.listenedSeconds, kind: "Tuner")
            model.stop()
        }
    }

    /// The open string nearest to what's playing.
    private var targetString: Int? {
        guard let note = model.note else { return nil }
        let strings = app.guitar.tuning.strings.map { $0 + app.guitar.capo }
        return strings.indices.min { abs(strings[$0] - note.midi) < abs(strings[$1] - note.midi) }
    }

    private var inTune: Bool {
        guard let note = model.note, let s = targetString else { return false }
        return app.guitar.midi(string: s, fret: 0) == note.midi && abs(note.cents) <= 5
    }

    private var instruction: String {
        guard let note = model.note, let s = targetString else { return "Play one string" }
        let wanted = app.guitar.midi(string: s, fret: 0)
        let offset = Double(note.midi - wanted) * 100 + note.cents
        if abs(offset) <= 5 { return "In tune" }
        return offset < 0 ? "Too low — tighten" : "Too high — loosen"
    }

    private func pluckSimulated(_ s: Int) {
        var synth = GuitarSynth(sampleRate: 48_000, seed: UInt64(s + 1))
        let detune = [-30.0, 12, -8, 22, -3, 0][s % 6]
        let hz = Pitch.frequency(midi: Double(app.guitar.midi(string: s, fret: 0)) + detune / 100)
        model.input.play(synth.pluck(frequency: hz, duration: 3, fundamentalWeight: s < 2 ? 0.5 : 1), at: model.input.now + 0.05)
    }
}

/// −50…+50 cents needle; green zone = tolerance.
struct CentsNeedle: View {
    var cents: Double?
    var tolerance: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let x = { (c: Double) in w / 2 + CGFloat(max(-50, min(50, c)) / 50) * (w / 2) }
            ZStack(alignment: .topLeading) {
                Capsule().fill(.quaternary).frame(height: 6).offset(y: 21)
                Capsule().fill(DesignTokens.right.opacity(0.35))
                    .frame(width: x(tolerance) - x(-tolerance), height: 6).offset(x: x(-tolerance), y: 21)
                ForEach([-50, -25, 0, 25, 50], id: \.self) { c in
                    Rectangle().fill(.secondary).frame(width: 1, height: c == 0 ? 20 : 10).offset(x: x(Double(c)), y: c == 0 ? 14 : 19)
                }
                if let cents {
                    Capsule()
                        .fill(abs(cents) <= tolerance ? DesignTokens.right : DesignTokens.close)
                        .frame(width: 4, height: 48)
                        .offset(x: x(cents) - 2)
                        .animation(.interactiveSpring(response: 0.15), value: cents)
                }
            }
        }
        .frame(height: 48)
        .padding(.horizontal, DesignTokens.spaceMD)
        .accessibilityHidden(true)
    }
}
