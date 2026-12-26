import Foundation
import SwiftData

enum PullResult: Equatable {
    /// First login on this device: everything was downloaded.
    case initialLoad(applied: Int)
    /// The server changed since the last pull: only the delta was downloaded.
    case updated(applied: Int)
    /// `lastModified` on the server is unchanged: nothing was downloaded.
    case upToDate
    /// The account has no data on the server yet.
    case noRemoteData
}

/// Local-first sync between SwiftData and Firestore.
///
/// Pull (server → device), driven by a timestamp:
/// 1. Read `users/{uid}.lastModified` (one document read).
/// 2. First login on this device → download everything.
/// 3. Otherwise download only documents with `serverUpdatedAt > lastServerModified`,
///    or nothing at all when `lastModified` has not moved.
///
/// Push (device → server): records with a pending status are written in batches.
/// Conflicts are resolved with last-write-wins on the client `updatedAt`.
@MainActor
final class SyncService {
    private let remote: RemoteStore
    private let local: LocalStore
    private let email: String
    private let now: () -> Date

    var uid: String { local.ownerId }

    init(remote: RemoteStore, local: LocalStore, email: String, now: @escaping () -> Date = Date.init) {
        self.remote = remote
        self.local = local
        self.email = email.lowercased()
        self.now = now
    }

    // MARK: - Pull

    @discardableResult
    func pull() async throws -> PullResult {
        let state = try local.prepareAccount(email: email)
        let meta = try await remote.fetchUserMeta(uid: uid)

        if !state.initialSyncDone {
            guard let meta else {
                state.initialSyncDone = true
                state.lastSyncedAt = now()
                try local.save()
                return .noRemoteData
            }
            let changes = try await remote.fetchChanges(uid: uid, since: nil)
            let applied = try merge(changes)
            state.initialSyncDone = true
            state.lastServerModified = meta.lastModified
            state.lastSyncedAt = now()
            try local.save()
            return .initialLoad(applied: applied)
        }

        guard let serverModified = meta?.lastModified else {
            return .upToDate
        }
        if let last = state.lastServerModified, serverModified <= last {
            state.lastSyncedAt = now()
            try local.save()
            return .upToDate
        }

        // `lastModified` is read before the query, so a write that lands in between is
        // fetched now and fetched again next time (harmless) rather than missed.
        let changes = try await remote.fetchChanges(uid: uid, since: state.lastServerModified)
        let applied = try merge(changes)
        state.lastServerModified = serverModified
        state.lastSyncedAt = now()
        try local.save()
        return .updated(applied: applied)
    }

    /// Applies server records with last-write-wins.
    /// - Returns: number of local records that changed.
    private func merge(_ changes: RemoteChanges) throws -> Int {
        var applied = 0

        for remoteCategory in changes.categories {
            if let existing = try local.category(id: remoteCategory.id) {
                // Local edit that is newer (or same age) than the server copy wins.
                if existing.isPending && existing.updatedAt >= remoteCategory.updatedAt { continue }
                if remoteCategory.isDeleted {
                    // Hidden now, physically removed by `purgeSyncedTombstones()` on next launch,
                    // so SwiftUI never touches a deleted model object.
                    existing.isTombstoned = true
                    existing.syncStatus = .synced
                } else {
                    existing.apply(remoteCategory)
                }
                applied += 1
            } else if !remoteCategory.isDeleted {
                local.context.insert(ExpenseCategory(remote: remoteCategory, ownerId: uid))
                applied += 1
            }
        }

        for remoteExpense in changes.expenses {
            if let existing = try local.expense(id: remoteExpense.id) {
                if existing.isPending && existing.updatedAt >= remoteExpense.updatedAt { continue }
                if remoteExpense.isDeleted {
                    existing.isTombstoned = true
                    existing.syncStatus = .synced
                } else {
                    existing.apply(remoteExpense)
                }
                applied += 1
            } else if !remoteExpense.isDeleted {
                local.context.insert(Expense(remote: remoteExpense, ownerId: uid))
                applied += 1
            }
        }

        try local.save()
        return applied
    }

    // MARK: - Push

    /// Pushes pending records.
    /// - Parameter expenseIds: limit the push to these expenses (plus the pending categories they use).
    ///   `nil` pushes everything that is pending.
    /// - Parameter categoryIds: limit the push to these categories. Ignored when both are `nil`.
    /// - Returns: number of records pushed.
    @discardableResult
    func pushPending(expenseIds: Set<String>? = nil, categoryIds: Set<String>? = nil) async throws -> Int {
        var expenses = try local.pendingExpenses()
        var categories = try local.pendingCategories()

        if expenseIds != nil || categoryIds != nil {
            expenses = expenses.filter { expenseIds?.contains($0.id) ?? false }
            let referenced = Set(expenses.map(\.categoryId))
            categories = categories.filter {
                (categoryIds?.contains($0.id) ?? false) || referenced.contains($0.id)
            }
        }
        guard !expenses.isEmpty || !categories.isEmpty else { return 0 }

        // Remember what was sent: a record edited while the request is in flight stays pending.
        let sentExpenses = expenses.map { ($0, $0.updatedAt) }
        let sentCategories = categories.map { ($0, $0.updatedAt) }

        try await remote.push(
            uid: uid,
            email: email,
            expenses: expenses.map(\.remoteRepresentation),
            categories: categories.map(\.remoteRepresentation)
        )

        // Synced tombstones stay hidden and are purged on next launch.
        for (expense, sentAt) in sentExpenses where expense.updatedAt == sentAt {
            expense.syncStatus = .synced
        }
        for (category, sentAt) in sentCategories where category.updatedAt == sentAt {
            category.syncStatus = .synced
        }

        let state = try local.prepareAccount(email: email)
        state.lastSyncedAt = now()
        try local.save()
        return sentExpenses.count + sentCategories.count
    }

    /// Push everything that is pending, then pull what other devices changed.
    func fullSync() async throws -> PullResult {
        try await pushPending()
        return try await pull()
    }
}
