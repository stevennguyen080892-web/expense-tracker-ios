import Foundation
import SwiftData

/// Per-account sync bookkeeping stored on the device.
@Model
final class SyncState {
    @Attribute(.unique) var ownerId: String
    /// Email of the account that owns the local data. Checked on every login.
    var email: String
    /// `true` once the first full download for this account has completed on this device.
    var initialSyncDone: Bool
    /// Server time (`users/{uid}.lastModified`) covered by the last successful pull.
    var lastServerModified: Date?
    /// Device time of the last successful sync, for display only.
    var lastSyncedAt: Date?

    init(ownerId: String, email: String) {
        self.ownerId = ownerId
        self.email = email
        self.initialSyncDone = false
        self.lastServerModified = nil
        self.lastSyncedAt = nil
    }
}
