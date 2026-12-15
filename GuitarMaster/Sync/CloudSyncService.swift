import CloudKit
import Foundation

/// Keeps the device owner's practice in step across their devices through their private iCloud
/// database. One record ("practice") holds the whole JSON as an asset; each sync fetches it,
/// merges (`PracticeMerge`), and saves the result. Opt-in from Settings. Other household members
/// stay on this device.
@MainActor
final class CloudSyncService: ObservableObject {
    enum Status: Equatable {
        case off, syncing
        case synced(Date)
        case unavailable(String)
        case failed(String)

        var text: String {
            switch self {
            case .off: "Off"
            case .syncing: "Syncing…"
            case .synced(let date): "Synced \(date.formatted(.relative(presentation: .named)))"
            case .unavailable(let why): why
            case .failed(let why): "Couldn't sync: \(why)"
            }
        }
    }

    static let containerID = "iCloud.com.danclayton.GuitarMaster"

    /// Built in only when signed with the iCloud entitlement (see Config/Shared.xcconfig);
    /// without it CloudKit calls would crash.
    #if ICLOUD_SYNC
    static let isAvailable = true
    #else
    static let isAvailable = false
    #endif
    private static let enabledKey = "iCloudSyncEnabled"
    private static let recordName = "practice"

    @Published private(set) var status: Status = .off
    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
            if isEnabled { Task { await sync() } } else { status = .off }
        }
    }

    private weak var app: AppModel?
    private var pending: Task<Void, Never>?
    private var isSyncing = false

    init(app: AppModel) {
        self.app = app
        self.isEnabled = Self.isAvailable && UserDefaults.standard.bool(forKey: Self.enabledKey)
    }

    /// Syncs a few seconds after a local change, so a burst of changes is one upload.
    func scheduleSync() {
        guard Self.isAvailable, isEnabled else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    func sync() async {
        #if ICLOUD_SYNC
        guard isEnabled, !isSyncing, let app, app.isOwnerActive else { return }
        isSyncing = true
        defer { isSyncing = false }
        status = .syncing
        do {
            let container = CKContainer(identifier: Self.containerID)
            guard try await container.accountStatus() == .available else {
                status = .unavailable("Sign in to iCloud in Settings to sync.")
                return
            }
            for attempt in 1...3 {
                do {
                    try await syncOnce(app: app, database: container.privateCloudDatabase)
                    status = .synced(Date())
                    return
                } catch let error as CKError where error.code == .serverRecordChanged && attempt < 3 {
                    continue   // another device saved in between: fetch and merge again
                }
            }
        } catch {
            status = .failed(error.localizedDescription)
        }
        #endif
    }

    #if ICLOUD_SYNC
    private func syncOnce(app: AppModel, database: CKDatabase) async throws {
        let id = CKRecord.ID(recordName: Self.recordName)
        var existing: CKRecord?
        do { existing = try await database.record(for: id) } catch let error as CKError where error.code == .unknownItem { existing = nil }

        var merged = app.data
        if let existing, let asset = existing["data"] as? CKAsset, let url = asset.fileURL {
            let remote = try JSONFileStore<PracticeData>.decode(Data(contentsOf: url))
            merged = PracticeMerge.merge(local: app.data, remote: remote)
            app.replaceOwnerData(with: merged)
            if merged == remote { return }
        }
        let record = existing ?? CKRecord(recordType: "Practice", recordID: id)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("practice-\(UUID().uuidString).json")
        try JSONFileStore<PracticeData>.encode(merged).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        record["data"] = CKAsset(fileURL: url)
        record["updatedAt"] = Date() as NSDate
        _ = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged)
            .saveResults[id]?.get()
    }
    #endif
}
