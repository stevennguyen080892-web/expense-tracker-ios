import Foundation
import FirebaseFirestore

final class FirestoreRemoteStore: RemoteStore {
    /// Firestore allows 500 writes per batch; one slot is kept for the user meta document.
    private static let batchLimit = 450

    private let db: Firestore

    init(db: Firestore = Firestore.firestore()) {
        self.db = db
    }

    private func userRef(_ uid: String) -> DocumentReference {
        db.collection("users").document(uid)
    }

    func fetchUserMeta(uid: String) async throws -> RemoteUserMeta? {
        // `.server` so a stale cache never hides remote changes.
        let snapshot = try await userRef(uid).getDocument(source: .server)
        guard snapshot.exists, let data = snapshot.data() else { return nil }
        return RemoteUserMeta(
            email: data["email"] as? String ?? "",
            lastModified: (data["lastModified"] as? Timestamp)?.dateValue()
        )
    }

    func fetchChanges(uid: String, since: Date?) async throws -> RemoteChanges {
        let user = userRef(uid)
        let expenseDocs = try await documents(in: user.collection("expenses"), since: since)
        let categoryDocs = try await documents(in: user.collection("categories"), since: since)
        return RemoteChanges(
            expenses: expenseDocs.compactMap { FirestoreMapper.expense(id: $0.documentID, data: $0.data()) },
            categories: categoryDocs.compactMap { FirestoreMapper.category(id: $0.documentID, data: $0.data()) }
        )
    }

    private func documents(in collection: CollectionReference, since: Date?) async throws -> [QueryDocumentSnapshot] {
        var query: Query = collection
        if let since {
            // Single-field range query: covered by Firestore's automatic index.
            query = query.whereField("serverUpdatedAt", isGreaterThan: Timestamp(date: since))
        }
        return try await query.getDocuments(source: .server).documents
    }

    func push(uid: String, email: String, expenses: [RemoteExpense], categories: [RemoteCategory]) async throws {
        let user = userRef(uid)
        // Categories first so expenses never reference a category that is not on the server yet.
        var writes: [(DocumentReference, [String: Any])] = []
        writes += categories.map { (user.collection("categories").document($0.id), FirestoreMapper.data(from: $0)) }
        writes += expenses.map { (user.collection("expenses").document($0.id), FirestoreMapper.data(from: $0)) }
        guard !writes.isEmpty else { return }

        var start = 0
        while start < writes.count {
            let end = min(start + Self.batchLimit, writes.count)
            let batch = db.batch()
            for (ref, data) in writes[start..<end] {
                batch.setData(data, forDocument: ref)
            }
            // Bump lastModified in every batch so other devices notice each committed chunk.
            batch.setData(
                ["email": email, "lastModified": FieldValue.serverTimestamp()],
                forDocument: user,
                merge: true
            )
            try await batch.commit()
            start = end
        }
    }

    func createUserMeta(uid: String, email: String) async throws {
        try await userRef(uid).setData(
            ["email": email, "lastModified": FieldValue.serverTimestamp()],
            merge: true
        )
    }
}

/// Manual mapping keeps the wire format explicit (amount as a string, server timestamps).
enum FirestoreMapper {
    private static let posix = Locale(identifier: "en_US_POSIX")

    static func data(from expense: RemoteExpense) -> [String: Any] {
        var data: [String: Any] = [
            "title": expense.title,
            // String to avoid binary floating point errors with money.
            "amount": NSDecimalNumber(decimal: expense.amount).stringValue,
            "date": Timestamp(date: expense.date),
            "categoryId": expense.categoryId,
            "locationName": expense.locationName,
            "notes": expense.notes,
            "createdAt": Timestamp(date: expense.createdAt),
            "updatedAt": Timestamp(date: expense.updatedAt),
            "isDeleted": expense.isDeleted,
            "serverUpdatedAt": FieldValue.serverTimestamp()
        ]
        if let latitude = expense.latitude, let longitude = expense.longitude {
            data["latitude"] = latitude
            data["longitude"] = longitude
        }
        return data
    }

    static func data(from category: RemoteCategory) -> [String: Any] {
        [
            "name": category.name,
            "iconName": category.iconName,
            "colorHex": category.colorHex,
            "createdAt": Timestamp(date: category.createdAt),
            "updatedAt": Timestamp(date: category.updatedAt),
            "isDeleted": category.isDeleted,
            "serverUpdatedAt": FieldValue.serverTimestamp()
        ]
    }

    static func expense(id: String, data: [String: Any]) -> RemoteExpense? {
        guard
            let title = data["title"] as? String,
            let amountString = data["amount"] as? String,
            let amount = Decimal(string: amountString, locale: posix),
            let date = (data["date"] as? Timestamp)?.dateValue(),
            let categoryId = data["categoryId"] as? String,
            let updatedAt = (data["updatedAt"] as? Timestamp)?.dateValue()
        else { return nil }

        return RemoteExpense(
            id: id,
            title: title,
            amount: amount,
            date: date,
            categoryId: categoryId,
            locationName: data["locationName"] as? String ?? "",
            latitude: data["latitude"] as? Double,
            longitude: data["longitude"] as? Double,
            notes: data["notes"] as? String ?? "",
            createdAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? updatedAt,
            updatedAt: updatedAt,
            isDeleted: data["isDeleted"] as? Bool ?? false,
            serverUpdatedAt: (data["serverUpdatedAt"] as? Timestamp)?.dateValue()
        )
    }

    static func category(id: String, data: [String: Any]) -> RemoteCategory? {
        guard
            let name = data["name"] as? String,
            let updatedAt = (data["updatedAt"] as? Timestamp)?.dateValue()
        else { return nil }

        return RemoteCategory(
            id: id,
            name: name,
            iconName: data["iconName"] as? String ?? "tag.fill",
            colorHex: data["colorHex"] as? String ?? "#8E8E93",
            createdAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? updatedAt,
            updatedAt: updatedAt,
            isDeleted: data["isDeleted"] as? Bool ?? false,
            serverUpdatedAt: (data["serverUpdatedAt"] as? Timestamp)?.dateValue()
        )
    }
}
