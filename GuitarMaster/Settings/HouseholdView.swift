import SwiftUI

/// Add, switch, rename and remove the people who learn on this iPhone.
struct HouseholdView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var removing: HouseholdMember?
    @State private var renaming: HouseholdMember?
    @State private var renameText = ""

    var body: some View {
        Form {
            Section {
                ForEach(app.household.members) { member in
                    Button { app.switchTo(member: member) } label: {
                        HStack {
                            Text(member.initials)
                                .font(.subheadline.weight(.semibold))
                                .frame(width: 36, height: 36)
                                .background(DesignTokens.accent.opacity(0.15), in: Circle())
                            Text(member.name).foregroundStyle(.primary)
                            Spacer()
                            if member.id == app.household.activeID {
                                Image(systemName: "checkmark").foregroundStyle(DesignTokens.accent)
                                    .accessibilityLabel("Playing now")
                            }
                        }
                    }
                    .swipeActions {
                        if !member.isOwner {
                            Button("Remove", role: .destructive) { removing = member }
                        }
                        Button("Rename") { renameText = member.name; renaming = member }.tint(.gray)
                    }
                }
            } footer: {
                Text("Tap to switch. Swipe to rename or remove.")
            }

            if app.household.members.count < Household.maxMembers {
                Section("Add someone") {
                    TextField("Name", text: $newName)
                        .textContentType(.name)
                        .submitLabel(.done)
                        .onSubmit(add)
                    Button("Add and switch", systemImage: "person.badge.plus", action: add)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .navigationTitle("People")
        .confirmationDialog("Remove \(removing?.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove and delete their progress", role: .destructive) {
                if let removing { app.remove(removing) }
                removing = nil
            }
        } message: { Text("Their lessons, history and guitars are deleted from this iPhone.") }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Save") { if let renaming { app.rename(renaming, to: renameText) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private func add() {
        guard app.addMember(named: newName) != nil else { return }
        newName = ""
        dismiss()
    }
}
