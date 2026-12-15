import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var sync: CloudSyncService
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRestart = false
    @State private var confirmReset = false
    @AppStorage("liveActivity") private var liveActivity = true
    @AppStorage("watchMetronome") private var watchMetronome = true
    @AppStorage("backingTracksInLessons") private var backingTracks = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink { HouseholdView() } label: {
                        LabeledContent("People", value: app.household.active.name)
                    }
                } footer: {
                    Text("Everyone who plays on this iPhone gets their own level, lessons and streak.")
                }

                Section("Guitars") {
                    ForEach(app.data.guitars) { guitar in
                        NavigationLink { GuitarDetailView(guitar: guitar) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(guitar.name)
                                    Text(guitar.tuningSummary).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if guitar.id == app.guitar.id { Image(systemName: "checkmark").foregroundStyle(DesignTokens.accent) }
                            }
                        }
                    }
                    Button("Add a guitar", systemImage: "plus") { app.addingGuitar = .init(replacing: nil) }
                }

                Section("Practice") {
                    Stepper("Daily goal: \(app.data.profile.dailyGoalMinutes) min",
                            value: Binding(get: { app.data.profile.dailyGoalMinutes }, set: { app.setDailyGoal($0) }), in: 5...120, step: 5)
                    Toggle("Left-handed diagrams", isOn: Binding(get: { app.data.profile.isLeftHanded }, set: { app.setLeftHanded($0) }))
                    Toggle(isOn: Binding(get: { app.data.profile.checksStrokes }, set: { app.setChecksStrokes($0) })) {
                        VStack(alignment: .leading) {
                            Text("Check strum direction")
                            Text("Experimental: hints when a down or up strum is the wrong way.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    ReminderRow()
                }

                Section {
                    Toggle("Lesson timer on the Lock Screen", isOn: $liveActivity)
                    Toggle("Tap the beat on Apple Watch", isOn: $watchMetronome)
                    Toggle(isOn: $backingTracks) {
                        VStack(alignment: .leading) {
                            Text("Backing band in chord lessons")
                            Text("Bass and drums under timed chord steps, with headphones only.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } header: { Text("Play along") } footer: {
                    Text("The watch taps each beat of the metronome and count-ins, so you can keep time without listening for the click.")
                }

                Section {
                    Button("Retake the benchmark") { dismiss(); app.benchmark = .init(experienced: false, allowLowering: false) }
                    Button("Restart my path", role: .destructive) { confirmRestart = true }
                } header: { Text("Level") } footer: {
                    Text("A retake can only move you forward. Restart my path clears lesson progress and lets the benchmark place you lower; your streak and history stay.")
                }

                if CloudSyncService.isAvailable {
                    Section {
                        Toggle("Sync with iCloud", isOn: $sync.isEnabled)
                        if sync.isEnabled { LabeledContent("Status", value: sync.status.text) }
                    } header: { Text("iCloud") } footer: {
                        Text(app.isOwnerActive ? "Your progress, guitars and tabs follow you to your other devices. Only \(app.household.members[0].name)'s practice syncs."
                             : "Only \(app.household.members[0].name)'s practice syncs; other people stay on this iPhone.")
                    }
                }

                Section {
                    LabeledContent("Listening", value: "On-device only")
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
                    Button("Delete all data", role: .destructive) { confirmReset = true }
                } header: { Text("About") }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Restart your path?", isPresented: $confirmRestart, titleVisibility: .visible) {
                Button("Restart and take the benchmark", role: .destructive) {
                    app.restartPath()
                    dismiss()
                    app.benchmark = .init(experienced: false, allowLowering: true)
                }
            } message: { Text("Lesson ticks and placement are cleared. Practice history and streak stay.") }
            .confirmationDialog("Delete all data?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) { app.resetEverything(); dismiss() }
            } message: { Text("Guitars, progress and history are removed from this iPhone. This can't be undone.") }
        }
    }
}

struct GuitarDetailView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var guitar: Guitar
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $guitar.name)
                Picker("Tuning", selection: $guitar.tuning) {
                    ForEach(Tuning.known + (Tuning.known.contains(guitar.tuning) ? [] : [guitar.tuning]), id: \.self) { t in
                        Text("\(t.name)").tag(t)
                    }
                }
                Stepper("Capo: \(guitar.capo == 0 ? "none" : "fret \(guitar.capo)")", value: $guitar.capo, in: 0...9)
                Stepper("A = \(Int(guitar.referenceHz.rounded())) Hz", value: $guitar.referenceHz, in: 415...466, step: 1)
            } footer: { Text(guitar.tuning.noteNames) }

            Section {
                Button("Listen to it again") { app.addingGuitar = .init(replacing: guitar) }
                if guitar.id != app.guitar.id {
                    Button("Use this guitar") { app.switchTo(guitar) }
                }
            }

            Section {
                LabeledContent("Sensitivity", value: String(format: "%.0f dB", 20 * log10(guitar.sensitivityGate)))
                LabeledContent("Latency offset", value: String(format: "%.0f ms", guitar.latencyOffset * 1000))
                NavigationLink("Calibrate") { CalibrationView(guitar: $guitar) }
            } header: { Text("Listening") } footer: { Text("Sensitivity and latency belong to the guitar: each one is louder or quieter in its usual spot.") }

            if app.data.guitars.count > 1 {
                Section { Button("Delete guitar", role: .destructive) { confirmDelete = true } }
            }
        }
        .navigationTitle(guitar.name)
        .onChange(of: guitar) { _, g in app.update(g) }
        .confirmationDialog("Delete \(guitar.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { app.delete(guitar); dismiss() }
        } message: { Text("Your progress stays; only this guitar's tuning and calibration are removed.") }
    }
}

/// Daily reminder hour (notification scheduling in `Reminders`).
struct ReminderRow: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        let hour = app.data.profile.reminderHour
        Toggle("Daily reminder", isOn: Binding(get: { hour != nil }, set: { on in
            Task {
                if on, await Reminders.requestPermission() { app.setReminderHour(18) } else { app.setReminderHour(nil) }
                await Reminders.schedule(hour: app.data.profile.reminderHour, streak: app.stats.streak(now: Date()))
            }
        }))
        if let hour {
            Picker("Time", selection: Binding(get: { hour }, set: { h in
                app.setReminderHour(h)
                Task { await Reminders.schedule(hour: h, streak: app.stats.streak(now: Date())) }
            })) {
                ForEach(6..<23) { h in Text(Self.label(h)).tag(h) }
            }
        }
    }

    static func label(_ hour: Int) -> String {
        var c = DateComponents(); c.hour = hour
        return Calendar.current.date(from: c).map { $0.formatted(date: .omitted, time: .shortened) } ?? "\(hour):00"
    }
}
