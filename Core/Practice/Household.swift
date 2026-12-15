import Foundation

/// Several people learning on one iPhone (Phase 3). Each person has their own practice file;
/// the first person (the device owner) keeps `practice.json` and is the one synced to iCloud.
struct Household: Codable, Hashable, Sendable {
    var members: [HouseholdMember] = [HouseholdMember(id: HouseholdMember.ownerID, name: "Me")]
    var activeID: UUID = HouseholdMember.ownerID

    static let maxMembers = 6
    static let fileName = "household.json"

    var active: HouseholdMember { members.first { $0.id == activeID } ?? members[0] }

    static func practiceFileName(for member: HouseholdMember) -> String {
        member.isOwner ? "practice.json" : "practice-\(member.id.uuidString).json"
    }

    @discardableResult
    mutating func add(name: String) -> HouseholdMember? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, members.count < Self.maxMembers else { return nil }
        let member = HouseholdMember(id: UUID(), name: trimmed)
        members.append(member)
        return member
    }

    mutating func rename(id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = members.firstIndex(where: { $0.id == id }) else { return }
        members[i].name = trimmed
    }

    /// The owner can't be removed. Returns the removed member.
    mutating func remove(id: UUID) -> HouseholdMember? {
        guard id != HouseholdMember.ownerID, let i = members.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = members.remove(at: i)
        if activeID == id { activeID = HouseholdMember.ownerID }
        return removed
    }

    mutating func activate(id: UUID) {
        if members.contains(where: { $0.id == id }) { activeID = id }
    }
}

struct HouseholdMember: Codable, Hashable, Identifiable, Sendable {
    static let ownerID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    var id: UUID
    var name: String
    var isOwner: Bool { id == Self.ownerID }
    var initials: String { String(name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased() }
}
