import SwiftUI

struct WatchMetronomeView: View {
    @EnvironmentObject private var metronome: WatchMetronome
    @State private var crown: Double = 80

    var body: some View {
        VStack(spacing: 8) {
            Text("\(Int(metronome.bpm))")
                .font(.system(size: 52, weight: .semibold, design: .rounded).monospacedDigit())
                .focusable()
                .digitalCrownRotation($crown, from: 40, through: 200, by: 1, sensitivity: .medium, isContinuous: false)
                .onChange(of: crown) { _, value in
                    metronome.bpm = value.rounded()
                    if metronome.isRunning, !metronome.followsPhone { metronome.start(at: Date().addingTimeInterval(0.1), fromPhone: false) }
                }
                .accessibilityLabel("\(Int(metronome.bpm)) beats per minute")
            Text(metronome.followsPhone ? "With iPhone" : "bpm").font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(0..<metronome.beatsPerBar, id: \.self) { i in
                    let lit = metronome.isRunning && metronome.beat >= 0 && metronome.beat % metronome.beatsPerBar == i
                    Circle().fill(lit ? Color.accentColor : Color.secondary.opacity(0.3)).frame(width: i == 0 ? 12 : 9, height: i == 0 ? 12 : 9)
                }
            }
            .accessibilityHidden(true)
            Button(metronome.isRunning ? "Stop" : "Start") { metronome.toggle() }
                .tint(metronome.isRunning ? .red : .accentColor)
        }
        .onAppear { crown = metronome.bpm }
        .onChange(of: metronome.bpm) { _, value in crown = value }
    }
}
