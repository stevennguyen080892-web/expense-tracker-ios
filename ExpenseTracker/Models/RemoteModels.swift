import Foundation

/// Server representation of an expense. Free of any Firebase types so it can be used in tests.
struct RemoteExpense: Equatable {
    var id: String
    var title: String
    var amount: Decimal
    var date: Date
    var categoryId: String
    var locationName: String
    var latitude: Double?
    var longitude: Double?
    var notes: String
    var createdAt: Date
    var updatedAt: Date
    var isDeleted: Bool
    /// Set by the server (`FieldValue.serverTimestamp()`); used for delta queries.
    var serverUpdatedAt: Date?
}

struct RemoteCategory: Equatable {
    var id: String
    var name: String
    var iconName: String
    var colorHex: String
    var createdAt: Date
    var updatedAt: Date
    var isDeleted: Bool
    var serverUpdatedAt: Date?
}

/// `users/{uid}` document.
struct RemoteUserMeta: Equatable {
    var email: String
    /// Server time of the last write to anything under this user.
    var lastModified: Date?
}

struct RemoteChanges: Equatable {
    var expenses: [RemoteExpense]
    var categories: [RemoteCategory]

    static let empty = RemoteChanges(expenses: [], categories: [])
}
