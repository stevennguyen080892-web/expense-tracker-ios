import Foundation

/// Local-only sync state of a record. Never sent to the server.
enum SyncStatus: String, Codable {
    /// Local copy matches what the server has.
    case synced
    /// Created or edited locally, not yet pushed.
    case pendingUpsert
    /// Deleted locally (tombstoned), deletion not yet pushed.
    case pendingDelete
}

/// Common shape of every record that is synced with Firestore.
protocol SyncableRecord: AnyObject {
    var id: String { get }
    var ownerId: String { get }
    var updatedAt: Date { get set }
    var isTombstoned: Bool { get set }
    var syncStatusRaw: String { get set }
}

extension SyncableRecord {
    var syncStatus: SyncStatus {
        get { SyncStatus(rawValue: syncStatusRaw) ?? .synced }
        set { syncStatusRaw = newValue.rawValue }
    }

    var isPending: Bool { syncStatus != .synced }

    /// Marks the record as changed locally so it will be pushed on the next sync.
    func markChanged(at date: Date = Date()) {
        updatedAt = date
        syncStatus = isTombstoned ? .pendingDelete : .pendingUpsert
    }
}
