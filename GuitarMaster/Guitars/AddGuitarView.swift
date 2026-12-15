import SwiftUI

/// "Listen to my guitar" (design §5.7): pluck each open string, thickest first; the app works out
/// the tuning, whether the guitar is tuned to itself, and saves it as one of your guitars.
struct AddGuitarView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = LiveListenModel(guitar: .starter)

    var replacing: Guitar?
    var onDone: (() -> Void)?

    @State private var name = ""
    @State private var phase: Phase = .name
    @State private var heard: [Double] = []
    @State private var retryString: Int?
    @State private var capo = 0
    @State private var keepReference = true

    enum Phase: Equatable { case name, listening, result }

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .name: nameStep
                case .listening: listeningStep
                case .result: resultStep
                }
            }
            .padding(DesignTokens.spaceMD)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DesignTokens.groupedBackground)
            .navigationTitle(replacing == nil ? "Add a guitar" : "Listen again")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { model.stop(); dismiss(); onDone?() } }
            }
        }
        .onAppear {
            name = replacing?.name ?? (app.data.guitars.isEmpty ? "My guitar" : "Guitar \(app.data.guitars.count + 1)")
            capo = replacing?.capo ?? 0
            if replacing != nil { phase = .listening }
        }
        .onChange(of: phase) { _, p in
            if p == .listening { Task { await model.start(); simulateNext() } } else { model.stop() }
        }
        .task { if phase == .listening { await model.start(); simulateNext() } }
        .onChange(of: model.stableFrequencies.count) { _, _ in collect() }
        .onDisappear { model.stop() }
    }

    // MARK: Steps

    private var nameStep: some View {
        VStack(spacing: DesignTokens.spaceLG) {
            Image(systemName: "guitars").font(.system(size: 64)).foregroundStyle(DesignTokens.accent)
            Text("Let's meet your guitar").font(DesignTokens.TypeStyle.hero).multilineTextAlignment(.center)
            Text("You'll pluck each string once, thickest to thinnest. Guitar Master works out how it's tuned.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            TextField("Name", text: $name).textFieldStyle(.roundedBorder).font(.title3).submitLabel(.next)
            Spacer()
            Button { phase = .listening } label: { Text("Start listening").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("It's in standard tuning — skip") { save(Guitar(name: name)) }
        }
    }

    private var currentString: Int { retryString ?? heard.count }

    private var listeningStep: some View {
        VStack(spacing: DesignTokens.spaceLG) {
            if let error = model.error {
                ContentUnavailableView("Can't listen", systemImage: "mic.slash", description: Text(error))
            }
            Text(retryString == nil ? "Pluck string \(Fretboard.stringNumber(currentString))" : "Pluck string \(Fretboard.stringNumber(currentString)) again")
                .font(DesignTokens.TypeStyle.hero)
            Text(currentString == 0 ? "The thickest one, closest to your face. Let it ring." : "The next one down. Let it ring.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack(spacing: DesignTokens.spaceSM) {
                ForEach(0..<6, id: \.self) { s in
                    VStack(spacing: 4) {
                        Capsule()
                            .fill(s < heard.count ? DesignTokens.right : s == currentString ? DesignTokens.accent : Color.secondary.opacity(0.3))
                            .frame(width: CGFloat(7 - s) + 2, height: 90)
                        Text(s < heard.count ? Pitch.name(midi: Pitch.nearest(frequency: heard[s]).midi, withOctave: false) : " ")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .gmCard()
            Text(model.noteName ?? " ").font(DesignTokens.TypeStyle.bigNumber(40)).foregroundStyle(.secondary)
            Spacer()
            if !heard.isEmpty {
                Button("Start over") { heard = []; retryString = nil; model.resetFrequencies(); simulateNext() }
            }
        }
    }

    private var recognition: TuningRecognizer.Result? { TuningRecognizer.recognize(frequencies: heard) }

    private var resultStep: some View {
        ScrollView {
            VStack(spacing: DesignTokens.spaceLG) {
                if let r = recognition {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 56)).foregroundStyle(DesignTokens.right)
                    Text(r.tuning.name).font(DesignTokens.TypeStyle.hero)
                    Text(r.isKnown ? r.tuning.noteNames : "A custom tuning, saved by its notes.").foregroundStyle(.secondary)
                    if abs(r.sharedOffsetCents) >= 15 {
                        VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
                            Label("Tuned to itself", systemImage: "tuningfork").font(.headline)
                            Text("Every string is about \(Int(abs(r.sharedOffsetCents).rounded())) cents \(r.sharedOffsetCents < 0 ? "flat" : "sharp") — in tune with itself, at A = \(Int(r.referenceHz.rounded())) Hz.")
                                .foregroundStyle(.secondary)
                            Picker("Pitch", selection: $keepReference) {
                                Text("Keep it (A = \(Int(r.referenceHz.rounded())))").tag(true)
                                Text("I'll tune to A = 440").tag(false)
                            }
                            .pickerStyle(.segmented)
                        }
                        .gmCard()
                    }
                    Stepper("Capo: \(capo == 0 ? "none" : "fret \(capo)")", value: $capo, in: 0...9).gmCard()
                    if !r.suspiciousStrings.isEmpty {
                        Label("String \(r.suspiciousStrings.map { "\(Fretboard.stringNumber($0))" }.joined(separator: ", ")) sounded unusual.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(DesignTokens.close)
                        Button("Pluck it again") { retry(r.suspiciousStrings[0]) }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button { if let r = recognition { saveRecognized(r) } } label: { Text("Save \(name)").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.large)
        }
    }

    // MARK: Logic

    /// Takes a string's pitch once it has rung steadily for ~10 frames.
    private func collect() {
        guard phase == .listening else { return }
        let frames = model.stableFrequencies
        guard let lastMidi = frames.last?.midi else { return }
        let run = frames.reversed().prefix { $0.midi == lastMidi }
        guard run.count >= 10 else { return }
        // Must be higher than the string before it (ignores a lingering previous string).
        if retryString == nil, let previous = heard.last, Pitch.midi(frequency: previous) >= Double(lastMidi) - 0.5 { return }
        let hz = run.map(\.hz).sorted()[run.count / 2]
        model.resetFrequencies()
        if let s = retryString {
            heard[s] = hz
            retryString = nil
            phase = .result
        } else {
            heard.append(hz)
            if heard.count == 6 { phase = .result } else { simulateNext() }
        }
    }

    private func retry(_ s: Int) {
        retryString = s
        phase = .listening
    }

    private func simulateNext() {
        guard AudioInput.isSimulated else { return }
        let s = currentString
        guard s < 6 else { return }
        var synth = GuitarSynth(sampleRate: 48_000, seed: UInt64(s + 3))
        let midi = Tuning.standard.strings[s]
        model.input.play(synth.pluck(frequency: Pitch.frequency(midi: Double(midi)), duration: 1.6, fundamentalWeight: s < 2 ? 0.5 : 1),
                         at: model.input.now + 1.0)
    }

    private func saveRecognized(_ r: TuningRecognizer.Result) {
        var guitar = replacing ?? Guitar(name: name)
        guitar.name = name
        guitar.tuning = r.tuning
        guitar.referenceHz = abs(r.sharedOffsetCents) >= 15 && keepReference ? r.referenceHz : 440
        guitar.capo = capo
        guitar.lastTuned = Date()
        save(guitar)
    }

    private func save(_ guitar: Guitar) {
        model.stop()
        app.add(guitar)
        dismiss()
        onDone?()
    }
}
