import Foundation
import SwiftData

/// SwiftData access for one signed-in account. Every query is scoped by `ownerId`,
/// so data of other accounts that signed in on this device is never visible.
@MainActor
final class LocalStore {
    let context: ModelContext
    let ownerId: String
    private let now: () -> Date

    init(context: ModelContext, ownerId: String, now: @escaping () -> Date = Date.init) {
        self.context = context
        self.ownerId = ownerId
        self.now = now
    }

    // MARK: - Account

    /// Returns the sync state of this account, creating it on first login on this device.
    /// Also verifies the email stored with the local data against the email used to log in.
    @discardableResult
    func prepareAccount(email: String) throws -> SyncState {
        let normalizedEmail = email.lowercased()
        let state = try syncState() ?? {
            let created = SyncState(ownerId: ownerId, email: normalizedEmail)
            context.insert(created)
            return created
        }()
        if state.email != normalizedEmail {
            // Same Firebase uid means the same account: the user changed their email.
            state.email = normalizedEmail
        }
        try save()
        return state
    }

    func syncState() throws -> SyncState? {
        let owner = ownerId
        var descriptor = FetchDescriptor<SyncState>(predicate: #Predicate { $0.ownerId == owner })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    // MARK: - Expenses

    /// Visible (non-deleted) expenses of this account.
    func expenses() throws -> [Expense] {
        let owner = ownerId
        let descriptor = FetchDescriptor<Expense>(
            predicate: #Predicate { $0.ownerId == owner && $0.isTombstoned == false },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        return try context.fetch(descriptor)
    }

    /// Includes tombstones; used when merging server data.
    func expense(id: String) throws -> Expense? {
        let owner = ownerId
        var descriptor = FetchDescriptor<Expense>(predicate: #Predicate { $0.ownerId == owner && $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func pendingExpenses() throws -> [Expense] {
        let owner = ownerId
        let synced = SyncStatus.synced.rawValue
        let descriptor = FetchDescriptor<Expense>(
            predicate: #Predicate { $0.ownerId == owner && $0.syncStatusRaw != synced }
        )
        return try context.fetch(descriptor)
    }

    @discardableResult
    func addExpense(_ value: ValidatedExpense, latitude: Double?, longitude: Double?) throws -> Expense {
        let timestamp = now()
        let expense = Expense(
            ownerId: ownerId,
            title: value.title,
            amount: value.amount,
            date: value.date,
            categoryId: value.categoryId,
            locationName: value.locationName,
            latitude: latitude,
            longitude: longitude,
            notes: value.notes,
            createdAt: timestamp,
            updatedAt: timestamp,
            syncStatus: .pendingUpsert
        )
        context.insert(expense)
        try save()
        return expense
    }

    func updateExpense(_ expense: Expense, with value: ValidatedExpense, latitude: Double?, longitude: Double?) throws {
        expense.title = value.title
        expense.amount = value.amount
        expense.date = value.date
        expense.categoryId = value.categoryId
        expense.locationName = value.locationName
        expense.latitude = latitude
        expense.longitude = longitude
        expense.notes = value.notes
        expense.markChanged(at: now())
        try save()
    }

    /// Soft delete: the tombstone is kept until the deletion has been pushed.
    func deleteExpense(_ expense: Expense) throws {
        expense.isTombstoned = true
        expense.markChanged(at: now())
        try save()
    }

    // MARK: - Categories

    /// Visible custom categories of this account.
    func customCategories() throws -> [ExpenseCategory] {
        let owner = ownerId
        let descriptor = FetchDescriptor<ExpenseCategory>(
            predicate: #Predicate { $0.ownerId == owner && $0.isTombstoned == false },
            sortBy: [SortDescriptor(\.name)]
        )
        return try context.fetch(descriptor)
    }

    /// Predefined categories followed by custom ones.
    func categoryOptions() throws -> [CategoryOption] {
        DefaultCategories.all + (try customCategories()).map(\.option)
    }

    func category(id: String) throws -> ExpenseCategory? {
        let owner = ownerId
        var descriptor = FetchDescriptor<ExpenseCategory>(predicate: #Predicate { $0.ownerId == owner && $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func pendingCategories() throws -> [ExpenseCategory] {
        let owner = ownerId
        let synced = SyncStatus.synced.rawValue
        let descriptor = FetchDescriptor<ExpenseCategory>(
            predicate: #Predicate { $0.ownerId == owner && $0.syncStatusRaw != synced }
        )
        return try context.fetch(descriptor)
    }

    @discardableResult
    func addCategory(name: String, iconName: String, colorHex: String) throws -> ExpenseCategory {
        let timestamp = now()
        let category = ExpenseCategory(
            ownerId: ownerId,
            name: name,
            iconName: iconName,
            colorHex: colorHex,
            createdAt: timestamp,
            updatedAt: timestamp,
            syncStatus: .pendingUpsert
        )
        context.insert(category)
        try save()
        return category
    }

    func updateCategory(_ category: ExpenseCategory, name: String, iconName: String, colorHex: String) throws {
        category.name = name
        category.iconName = iconName
        category.colorHex = colorHex
        category.markChanged(at: now())
        try save()
    }

    func expenseCount(categoryId: String) throws -> Int {
        try expenses().filter { $0.categoryId == categoryId }.count
    }

    /// Deletes a custom category and moves its expenses to "Other".
    /// - Returns: ids of the expenses that were reassigned (they must be pushed too).
    @discardableResult
    func deleteCategory(_ category: ExpenseCategory) throws -> [String] {
        let timestamp = now()
        let affected = try expenses().filter { $0.categoryId == category.id }
        for expense in affected {
            expense.categoryId = DefaultCategories.otherId
            expense.markChanged(at: timestamp)
        }
        category.isTombstoned = true
        category.markChanged(at: timestamp)
        try save()
        return affected.map(\.id)
    }

    // MARK: - Misc

    /// Physically removes deletions that the server already knows about.
    /// Called once per session, before any view holds model objects.
    func purgeSyncedTombstones() throws {
        let owner = ownerId
        let synced = SyncStatus.synced.rawValue
        let expenses = try context.fetch(FetchDescriptor<Expense>(
            predicate: #Predicate { $0.ownerId == owner && $0.isTombstoned == true && $0.syncStatusRaw == synced }
        ))
        let categories = try context.fetch(FetchDescriptor<ExpenseCategory>(
            predicate: #Predicate { $0.ownerId == owner && $0.isTombstoned == true && $0.syncStatusRaw == synced }
        ))
        for expense in expenses { context.delete(expense) }
        for category in categories { context.delete(category) }
        try save()
    }

    func pendingCount() throws -> Int {
        try pendingExpenses().count + pendingCategories().count
    }

    func save() throws {
        if context.hasChanges {
            try context.save()
        }
    }
}
