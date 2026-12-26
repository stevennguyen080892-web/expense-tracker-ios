import Foundation
import SwiftData

/// A user-created category. Predefined categories are static (see `DefaultCategories`)
/// and are never stored or synced.
@Model
final class ExpenseCategory: SyncableRecord {
    @Attribute(.unique) var id: String
    var ownerId: String
    var name: String
    var iconName: String
    var colorHex: String
    var createdAt: Date
    var updatedAt: Date
    var isTombstoned: Bool
    var syncStatusRaw: String

    init(
        id: String = UUID().uuidString,
        ownerId: String,
        name: String,
        iconName: String,
        colorHex: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isTombstoned: Bool = false,
        syncStatus: SyncStatus = .pendingUpsert
    ) {
        self.id = id
        self.ownerId = ownerId
        self.name = name
        self.iconName = iconName
        self.colorHex = colorHex
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isTombstoned = isTombstoned
        self.syncStatusRaw = syncStatus.rawValue
    }

    var option: CategoryOption {
        CategoryOption(id: id, name: name, iconName: iconName, colorHex: colorHex, isDefault: false)
    }
}

// MARK: - Remote mapping

extension ExpenseCategory {
    convenience init(remote: RemoteCategory, ownerId: String) {
        self.init(
            id: remote.id,
            ownerId: ownerId,
            name: remote.name,
            iconName: remote.iconName,
            colorHex: remote.colorHex,
            createdAt: remote.createdAt,
            updatedAt: remote.updatedAt,
            isTombstoned: false,
            syncStatus: .synced
        )
    }

    func apply(_ remote: RemoteCategory) {
        name = remote.name
        iconName = remote.iconName
        colorHex = remote.colorHex
        createdAt = remote.createdAt
        updatedAt = remote.updatedAt
        isTombstoned = false
        syncStatus = .synced
    }

    var remoteRepresentation: RemoteCategory {
        RemoteCategory(
            id: id,
            name: name,
            iconName: iconName,
            colorHex: colorHex,
            createdAt: createdAt,
            updatedAt: updatedAt,
            isDeleted: isTombstoned,
            serverUpdatedAt: nil
        )
    }
}
