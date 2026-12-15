import SwiftUI

/// Practice tab: free play, metronome, chord library, and the listening lab (the Phase 0 spike).
struct PracticeView: View {
    @EnvironmentObject private var app: AppModel
    @State private var importing = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { app.start(DailySession.build(data: app.data, guitar: app.guitar)) } label: {
                        Label("Today's session", systemImage: "list.bullet.clipboard")
                    }
                } footer: {
                    Text("Warm-up, your next lesson, your trouble spots and a song.")
                }
                Section("Games") {
                    gameRow("Note finder", id: Games.noteFinderID, symbol: "scope") {
                        app.start(Games.noteFinder(guitar: app.guitar))
                    }
                    ForEach(Games.speedRunPairs, id: \.0) { a, b in
                        gameRow("\(a) ↔ \(b) speed run", id: Games.speedRunID(a, b), symbol: "stopwatch") {
                            app.start(Games.speedRun(a, b))
                        }
                    }
                }
                Section {
                    ForEach(app.data.importedTabs) { tab in
                        Button { app.start(tab) } label: {
                            VStack(alignment: .leading) {
                                Text(tab.title)
                                Text(tab.summary).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { app.deleteTabs(at: $0) }
                    Button("Import tab", systemImage: "square.and.arrow.down") { importing = true }
                } header: {
                    Text("Your tabs")
                }
                Section {
                    NavigationLink { FreePlayView() } label: {
                        Label("Free play", systemImage: "waveform")
                    }
                    NavigationLink { JamView() } label: {
                        Label("Backing tracks", systemImage: "music.quarternote.3")
                    }
                    NavigationLink { MetronomeView() } label: {
                        Label("Metronome", systemImage: "metronome")
                    }
                    NavigationLink { ChordLibraryView() } label: {
                        Label("Chord library", systemImage: "square.grid.3x3")
                    }
                }
                Section {
                    NavigationLink { ListeningSpikeView() } label: {
                        Label("Listening lab", systemImage: "waveform.badge.magnifyingglass")
                    }
                } footer: {
                    Text("Diagnostics: live detector readings, latency and metronome-bleed tests, and recording fixtures.")
                }
            }
            .navigationTitle("Practice")
            .sheet(isPresented: $importing) { TabImportView() }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { GuitarSwitcher() } }
        }
    }

    private func gameRow(_ title: String, id: String, symbol: String, start: @escaping () -> Void) -> some View {
        Button(action: start) {
            HStack {
                Label(title, systemImage: symbol)
                Spacer()
                if let best = app.data.gameBests[id] {
                    Text("Best \(best)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct ChordLibraryView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160))], spacing: DesignTokens.spaceMD) {
                ForEach(ChordShape.openChords + ChordShape.extraChords) { shape in
                    ChordDiagramView(shape: shape, leftHanded: app.data.profile.isLeftHanded).gmCard()
                }
            }
            .padding(DesignTokens.spaceMD)
        }
        .background(DesignTokens.groupedBackground)
        .navigationTitle("Chords")
    }
}

/// Noise-click metronome (design §5.5) with tap tempo.
struct MetronomeView: View {
    @EnvironmentObject private var app: AppModel
    @State private var bpm: Double = 80
    @State private var running = false
    @State private var beat = -1
    @State private var timer: DispatchSourceTimer?
    @State private var input: AudioInput?
    @State private var taps: [Date] = []
    @State private var started = Date()

    var body: some View {
        VStack(spacing: DesignTokens.spaceXL) {
            Spacer()
            Text("\(Int(bpm))").font(DesignTokens.TypeStyle.bigNumber(96)).monospacedDigit().contentTransition(.numericText())
            Text("beats per minute").foregroundStyle(.secondary)
            BeatIndicator(beat: running ? beat : nil)
            Slider(value: $bpm, in: 40...200, step: 1).padding(.horizontal, DesignTokens.spaceLG)
                .onChange(of: bpm) { _, _ in if running { restart() } }
                .accessibilityLabel("Tempo")
            HStack(spacing: DesignTokens.spaceMD) {
                Button("Tap") { tap() }.buttonStyle(.bordered).controlSize(.large)
                Button { if running { stop() } else { Task { await start() } } } label: {
                    Label(running ? "Stop" : "Start", systemImage: running ? "stop.fill" : "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
            }
            .padding(.horizontal, DesignTokens.spaceMD)
            Spacer()
        }
        .navigationTitle("Metronome")
        .onDisappear { stop() }
    }

    private func start() async {
        let input = AudioInput()
        try? await input.start { _, _ in }
        self.input = input
        running = true
        started = Date()
        restart()
    }

    private func restart() {
        timer?.cancel()
        WatchLink.shared.startMetronome(bpm: bpm, at: Date().addingTimeInterval(0.05))
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + 0.05, repeating: 60 / bpm, leeway: .milliseconds(1))
        t.setEventHandler {
            MainActor.assumeIsolated {
                _ = input?.playClick()
                beat += 1
                if beat % 4 == 0 { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
            }
        }
        timer = t
        t.resume()
    }

    private func stop() {
        guard running else { return }
        timer?.cancel()
        timer = nil
        WatchLink.shared.stopMetronome()
        input?.stop()
        input = nil
        running = false
        beat = -1
        app.recordPractice(seconds: Date().timeIntervalSince(started), kind: "Metronome")
    }

    private func tap() {
        let now = Date()
        taps = (taps + [now]).filter { now.timeIntervalSince($0) < 3 }
        guard taps.count >= 2 else { return }
        let gaps = zip(taps.dropFirst(), taps).map { $0.timeIntervalSince($1) }
        bpm = min(200, max(40, (60 / (gaps.reduce(0, +) / Double(gaps.count))).rounded()))
    }
}
