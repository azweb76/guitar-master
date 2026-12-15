import Foundation

/// Merges two copies of PracticeData (this device and iCloud) without losing practice:
/// sessions, tabs and placement history are unioned by id (deletions win), lesson progress keeps
/// the best of each, guitars keep the newer edit, the newer profile wins. Deterministic and
/// idempotent: merge(a, merge(a, b)) == merge(a, b).
enum PracticeMerge {
    static func merge(local: PracticeData, remote: PracticeData) -> PracticeData {
        var m = local

        if newer(remote.profileUpdatedAt, than: local.profileUpdatedAt) {
            m.profile = remote.profile
            m.profileUpdatedAt = remote.profileUpdatedAt
        }
        m.profile.hasCompletedOnboarding = local.profile.hasCompletedOnboarding || remote.profile.hasCompletedOnboarding

        m.sessions = union(local.sessions, remote.sessions, id: \.id)
            .sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date < $1.date }

        for (id, theirs) in remote.lessons {
            guard let mine = m.lessons[id] else { m.lessons[id] = theirs; continue }
            m.lessons[id] = LessonProgress(
                attempts: max(mine.attempts, theirs.attempts),
                completed: mine.completed || theirs.completed,
                bestPitch: max(mine.bestPitch, theirs.bestPitch),
                bestTiming: [mine.bestTiming, theirs.bestTiming].compactMap { $0 }.max(),
                lastPlayed: [mine.lastPlayed, theirs.lastPlayed].compactMap { $0 }.max())
        }

        m.deletedGuitarIDs = local.deletedGuitarIDs.union(remote.deletedGuitarIDs)
        var guitars = Dictionary(local.guitars.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for g in remote.guitars {
            if let mine = guitars[g.id], (mine.updatedAt ?? .distantPast) >= (g.updatedAt ?? .distantPast) { continue }
            guitars[g.id] = g
        }
        let order = local.guitars.map(\.id) + remote.guitars.map(\.id)
        m.guitars = order.reduce(into: [UUID]()) { if !$0.contains($1) { $0.append($1) } }
            .compactMap { guitars[$0] }
            .filter { !m.deletedGuitarIDs.contains($0.id) }
        if let active = m.activeGuitarID, !m.guitars.contains(where: { $0.id == active }) {
            m.activeGuitarID = m.guitars.first?.id
        }

        m.placementHistory = union(local.placementHistory, remote.placementHistory, id: \.date).sorted { $0.date < $1.date }
        if let theirs = remote.placement, (m.placement?.rank ?? -1) < theirs.rank { m.placement = theirs }

        for (game, score) in remote.gameBests { m.gameBests[game] = max(m.gameBests[game] ?? 0, score) }

        m.deletedTabIDs = local.deletedTabIDs.union(remote.deletedTabIDs)
        m.importedTabs = union(local.importedTabs, remote.importedTabs, id: \.id).filter { !m.deletedTabIDs.contains($0.id) }
        return m
    }

    private static func newer(_ a: Date?, than b: Date?) -> Bool {
        switch (a, b) {
        case (nil, _): false
        case (.some, nil): true
        case let (a?, b?): a > b
        }
    }

    private static func union<T, ID: Hashable>(_ local: [T], _ remote: [T], id: KeyPath<T, ID>) -> [T] {
        var seen = Set(local.map { $0[keyPath: id] })
        var result = local
        for item in remote where !seen.contains(item[keyPath: id]) {
            result.append(item)
            seen.insert(item[keyPath: id])
        }
        return result
    }
}
