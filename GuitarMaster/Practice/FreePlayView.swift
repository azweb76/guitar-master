import SwiftUI

/// Free play: play anything; see the notes and chord names as you go.
struct FreePlayView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = LiveListenModel(guitar: .starter, namesChords: true)

    var body: some View {
        ScrollView {
            VStack(spacing: DesignTokens.spaceLG) {
                if let error = model.error {
                    ContentUnavailableView("Can't listen", systemImage: "mic.slash", description: Text(error))
                }
                HStack(alignment: .top, spacing: DesignTokens.spaceMD) {
                    VStack(spacing: 4) {
                        Text("Note").font(.caption).foregroundStyle(.secondary)
                        Text(model.note.map { Pitch.name(midi: $0.midi) } ?? "–").font(DesignTokens.TypeStyle.bigNumber(56))
                    }
                    .gmCard()
                    VStack(spacing: 4) {
                        Text("Chord").font(.caption).foregroundStyle(.secondary)
                        Text(model.chord ?? "–").font(DesignTokens.TypeStyle.bigNumber(56))
                    }
                    .gmCard()
                }
                if let note = model.note {
                    FretboardView(marks: Fretboard.positions(of: note.midi, on: app.guitar, maxFret: 5), guitar: app.guitar,
                                  leftHanded: app.data.profile.isLeftHanded)
                        .gmCard()
                } else if let chord = model.chord.flatMap(ChordShape.named) {
                    ChordDiagramView(shape: chord, leftHanded: app.data.profile.isLeftHanded).gmCard()
                }
                VStack(alignment: .leading, spacing: DesignTokens.spaceXS) {
                    Text("Recent notes").font(.headline)
                    if model.recent.isEmpty {
                        Text("Play something.").foregroundStyle(.secondary)
                    } else {
                        Text(model.recent.prefix(12).reversed().map(\.name).joined(separator: "  "))
                            .font(.body.monospaced())
                    }
                }
                .gmCard()
                if AudioInput.isSimulated {
                    Button("Simulator: play a riff") { playRiff() }.buttonStyle(.bordered)
                }
            }
            .padding(DesignTokens.spaceMD)
        }
        .background(DesignTokens.groupedBackground)
        .navigationTitle("Free play")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { GuitarSwitcher() } }
        .task(id: app.guitar.id) {
            model.stop()
            model.guitar = app.guitar
            await model.start()
        }
        .onDisappear {
            app.recordPractice(seconds: model.listenedSeconds, kind: "Free play")
            model.stop()
        }
    }

    private func playRiff() {
        var synth = GuitarSynth(sampleRate: 48_000, seed: 21)
        var t = model.input.now + 0.3
        for name in ["E3", "G3", "A3", "E3", "G3", "B3", "A3"] {
            model.input.play(synth.pluck(frequency: Pitch.frequency(midi: Double(Pitch.parse(name)!)), duration: 0.5), at: t)
            t += 0.35
        }
        for shape in [ChordShape.g, .d] {
            model.input.play(synth.strum(shape, duration: 1.6), at: t + 0.4)
            t += 1.6
        }
    }
}
