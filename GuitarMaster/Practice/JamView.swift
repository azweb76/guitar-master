import AVFoundation
import SwiftUI

/// Backing tracks to play along with, out loud or in headphones. No grading: the current chord
/// and the next one are shown in time with the band.
struct JamView: View {
    @EnvironmentObject private var app: AppModel
    @State private var progression = BackingTrack.progressions[0]
    @State private var bpm: Double = 80
    @State private var playing = false
    @State private var startedAt: Date?
    @State private var output = DemoOutput()
    @State private var sessionStart = Date()

    var body: some View {
        Form {
            Section {
                Picker("Progression", selection: $progression) {
                    ForEach(BackingTrack.progressions) { Text($0.name).tag($0) }
                }
                .onChange(of: progression) { _, p in bpm = p.bpm; if playing { stop() } }
                Stepper("Tempo: \(Int(bpm)) bpm", value: $bpm, in: 50...160, step: 5)
                    .onChange(of: bpm) { _, _ in if playing { stop() } }
            }

            Section {
                TimelineView(.periodic(from: .now, by: 0.05)) { context in
                    let position = position(at: context.date)
                    HStack(alignment: .top, spacing: DesignTokens.spaceLG) {
                        if let shape = ChordShape.named(position.chord, on: app.guitar.tuning) {
                            ChordDiagramView(shape: shape, leftHanded: app.data.profile.isLeftHanded)
                        }
                        VStack {
                            Text("Next").font(.caption).foregroundStyle(.secondary)
                            if let next = ChordShape.named(position.next, on: app.guitar.tuning) {
                                ChordDiagramView(shape: next, leftHanded: app.data.profile.isLeftHanded, compact: true)
                            }
                            Text(position.next).font(.headline)
                        }
                        .opacity(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    BeatIndicator(beat: playing ? position.beat : nil, beatsPerBar: progression.beatsPerBar)
                }
            }

            Section {
                Button {
                    if playing { stop() } else { start() }
                } label: {
                    Label(playing ? "Stop" : "Play", systemImage: playing ? "stop.fill" : "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .listRowBackground(Color.clear)
            } footer: {
                Text("Strum along on each chord. In lessons, turn on backing tracks in Settings and use headphones so the band doesn't drown out your guitar.")
            }
        }
        .navigationTitle("Backing tracks")
        .onDisappear { stop() }
    }

    private func position(at date: Date) -> (chord: String, next: String, beat: Int) {
        let chords = progression.chords
        guard let startedAt, playing else { return (chords[0], chords[1 % chords.count], 0) }
        let beat = max(0, Int(date.timeIntervalSince(startedAt) / (60 / bpm)))
        let bar = beat / progression.beatsPerBar
        return (chords[bar % chords.count], chords[(bar + 1) % chords.count], beat)
    }

    private func start() {
        // One pass of the progression, looped seamlessly (the render's tail ring is trimmed to the loop).
        let beats = progression.chords.count * progression.beatsPerBar
        var samples = BackingTrack().render(chords: progression.chords, beatsPerBar: progression.beatsPerBar, bars: progression.chords.count, bpm: bpm)
        samples = Array(samples.prefix(Int(Double(beats) * 60 / bpm * 48_000)))
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        output = DemoOutput()
        output.play(samples, sampleRate: 48_000, loops: true)
        startedAt = Date()
        sessionStart = Date()
        playing = true
    }

    private func stop() {
        guard playing else { return }
        output.stop()
        playing = false
        startedAt = nil
        app.recordPractice(seconds: Date().timeIntervalSince(sessionStart), kind: "Backing track")
    }
}
