import Foundation
@testable import ExpenseTracker

/// In-memory Firestore stand-in with a fake server clock.
final class MockRemoteStore: RemoteStore {
    struct Failure: Error {}

    var meta: RemoteUserMeta?
    var expenses: [String: RemoteExpense] = [:]
    var categories: [String: RemoteCategory] = [:]

    private(set) var fetchMetaCount = 0
    private(set) var fetchChangesSinceValues: [Date?] = []
    private(set) var pushedExpenseIds: [[String]] = []
    private(set) var pushedCategoryIds: [[String]] = []

    var shouldFail = false
    private var clock = Date(timeIntervalSince1970: 1_700_000_000)

    private func tick() -> Date {
        clock = clock.addingTimeInterval(1)
        return clock
    }

    // MARK: RemoteStore

    func fetchUserMeta(uid: String) async throws -> RemoteUserMeta? {
        if shouldFail { throw Failure() }
        fetchMetaCount += 1
        return meta
    }

    func fetchChanges(uid: String, since: Date?) async throws -> RemoteChanges {
        if shouldFail { throw Failure() }
        fetchChangesSinceValues.append(since)
        func isNew(_ stamp: Date?) -> Bool {
            guard let since else { return true }
            guard let stamp else { return false }
            return stamp > since
        }
        return RemoteChanges(
            expenses: expenses.values.filter { isNew($0.serverUpdatedAt) }.sorted { $0.id < $1.id },
            categories: categories.values.filter { isNew($0.serverUpdatedAt) }.sorted { $0.id < $1.id }
        )
    }

    func push(uid: String, email: String, expenses: [RemoteExpense], categories: [RemoteCategory]) async throws {
        if shouldFail { throw Failure() }
        let stamp = tick()
        for var expense in expenses {
            expense.serverUpdatedAt = stamp
            self.expenses[expense.id] = expense
        }
        for var category in categories {
            category.serverUpdatedAt = stamp
            self.categories[category.id] = category
        }
        meta = RemoteUserMeta(email: email, lastModified: stamp)
        pushedExpenseIds.append(expenses.map(\.id))
        pushedCategoryIds.append(categories.map(\.id))
    }

    func createUserMeta(uid: String, email: String) async throws {
        meta = RemoteUserMeta(email: email, lastModified: tick())
    }

    // MARK: Helpers simulating another device

    func simulateRemoteWrite(expense: RemoteExpense) {
        var expense = expense
        let stamp = tick()
        expense.serverUpdatedAt = stamp
        expenses[expense.id] = expense
        meta = RemoteUserMeta(email: meta?.email ?? "", lastModified: stamp)
    }

    func simulateRemoteWrite(category: RemoteCategory) {
        var category = category
        let stamp = tick()
        category.serverUpdatedAt = stamp
        categories[category.id] = category
        meta = RemoteUserMeta(email: meta?.email ?? "", lastModified: stamp)
    }
}

enum Fixtures {
    static let base = Date(timeIntervalSince1970: 1_700_000_000)

    static func remoteExpense(
        id: String = UUID().uuidString,
        title: String = "Lunch",
        amount: Decimal = 12.5,
        categoryId: String = "default.food",
        updatedAt: Date = base,
        isDeleted: Bool = false
    ) -> RemoteExpense {
        RemoteExpense(
            id: id,
            title: title,
            amount: amount,
            date: base,
            categoryId: categoryId,
            locationName: "",
            latitude: nil,
            longitude: nil,
            notes: "",
            createdAt: base,
            updatedAt: updatedAt,
            isDeleted: isDeleted,
            serverUpdatedAt: nil
        )
    }

    static func remoteCategory(id: String = UUID().uuidString, name: String = "Coffee", updatedAt: Date = base) -> RemoteCategory {
        RemoteCategory(
            id: id,
            name: name,
            iconName: "cup.and.saucer.fill",
            colorHex: "#A2845E",
            createdAt: base,
            updatedAt: updatedAt,
            isDeleted: false,
            serverUpdatedAt: nil
        )
    }

    static func validated(title: String = "Taxi", amount: Decimal = 5, categoryId: String = "default.transportation") -> ValidatedExpense {
        ValidatedExpense(title: title, amount: amount, date: base, categoryId: categoryId, locationName: "", notes: "")
    }
}
