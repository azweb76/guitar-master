import SwiftUI
import UIKit

/// Paste plain-text tab, check what was read, and save it as a play-along lesson.
struct TabImportView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var title = ""
    @State private var bpm = 70.0

    private var parsed: TabParser.Result? { TabParser.parse(text, guitar: app.guitar) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(minHeight: 180)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .accessibilityLabel("Tab text")
                    if UIPasteboard.general.hasStrings {
                        Button("Paste", systemImage: "doc.on.clipboard") { text = UIPasteboard.general.string ?? "" }
                    }
                } header: {
                    Text("Tab")
                } footer: {
                    Text("Six lines per staff, high e on top, like e|--0--3--|. Where strings sound together, the highest note is the melody.")
                }

                if let parsed {
                    Section("Found") {
                        LabeledContent("Notes", value: "\(parsed.notes.count)")
                        LabeledContent("Staves", value: "\(parsed.staves)")
                        TabStaffView(items: parsed.notes.prefix(16).compactMap { n in
                            n.position.map { .init(position: $0, isCurrent: false, isDone: false) }
                        })
                    }
                    Section {
                        TextField("Title", text: $title)
                        Stepper("Tempo: \(Int(bpm)) bpm", value: $bpm, in: 40...160, step: 5)
                    }
                } else if !text.isEmpty {
                    Section {
                        Label("No tab found yet — each staff needs six lines of dashes and fret numbers.", systemImage: "questionmark.circle")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Import tab")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let parsed else { return }
                        let name = title.trimmingCharacters(in: .whitespaces)
                        app.saveTab(TabParser.lesson(title: name.isEmpty ? "My tab" : name, notes: parsed.notes, bpm: bpm))
                        dismiss()
                    }
                    .disabled(parsed == nil)
                }
            }
        }
    }
}
