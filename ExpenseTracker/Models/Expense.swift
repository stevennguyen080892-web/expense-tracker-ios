import Foundation
import SwiftData

@Model
final class Expense: SyncableRecord {
    @Attribute(.unique) var id: String
    /// Firebase uid of the owner. Local data of several accounts can live on one device.
    var ownerId: String

    var title: String
    var amount: Decimal
    var date: Date
    var categoryId: String

    var locationName: String
    var latitude: Double?
    var longitude: Double?

    var notes: String

    var createdAt: Date
    /// Client time of the last edit, used for last-write-wins.
    var updatedAt: Date
    /// Soft delete flag. `isDeleted` is avoided because `PersistentModel` already declares it.
    var isTombstoned: Bool
    var syncStatusRaw: String

    init(
        id: String = UUID().uuidString,
        ownerId: String,
        title: String,
        amount: Decimal,
        date: Date,
        categoryId: String,
        locationName: String = "",
        latitude: Double? = nil,
        longitude: Double? = nil,
        notes: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isTombstoned: Bool = false,
        syncStatus: SyncStatus = .pendingUpsert
    ) {
        self.id = id
        self.ownerId = ownerId
        self.title = title
        self.amount = amount
        self.date = date
        self.categoryId = categoryId
        self.locationName = locationName
        self.latitude = latitude
        self.longitude = longitude
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isTombstoned = isTombstoned
        self.syncStatusRaw = syncStatus.rawValue
    }

    var hasCoordinate: Bool { latitude != nil && longitude != nil }
}

extension Expense: ExpenseFilterable {}

// MARK: - Remote mapping

extension Expense {
    convenience init(remote: RemoteExpense, ownerId: String) {
        self.init(
            id: remote.id,
            ownerId: ownerId,
            title: remote.title,
            amount: remote.amount,
            date: remote.date,
            categoryId: remote.categoryId,
            locationName: remote.locationName,
            latitude: remote.latitude,
            longitude: remote.longitude,
            notes: remote.notes,
            createdAt: remote.createdAt,
            updatedAt: remote.updatedAt,
            isTombstoned: false,
            syncStatus: .synced
        )
    }

    func apply(_ remote: RemoteExpense) {
        title = remote.title
        amount = remote.amount
        date = remote.date
        categoryId = remote.categoryId
        locationName = remote.locationName
        latitude = remote.latitude
        longitude = remote.longitude
        notes = remote.notes
        createdAt = remote.createdAt
        updatedAt = remote.updatedAt
        isTombstoned = false
        syncStatus = .synced
    }

    var remoteRepresentation: RemoteExpense {
        RemoteExpense(
            id: id,
            title: title,
            amount: amount,
            date: date,
            categoryId: categoryId,
            locationName: locationName,
            latitude: latitude,
            longitude: longitude,
            notes: notes,
            createdAt: createdAt,
            updatedAt: updatedAt,
            isDeleted: isTombstoned,
            serverUpdatedAt: nil
        )
    }
}
