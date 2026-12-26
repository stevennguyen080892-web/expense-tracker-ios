import XCTest
import SwiftData
@testable import ExpenseTracker

@MainActor
final class SyncServiceTests: XCTestCase {
    private var container: ModelContainer!
    private var remote: MockRemoteStore!
    private var local: LocalStore!
    private var sync: SyncService!
    private var now = Fixtures.base

    private let uid = "user-a"
    private let email = "a@example.com"

    override func setUp() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try ModelContainer(for: Expense.self, ExpenseCategory.self, SyncState.self, configurations: config)
        remote = MockRemoteStore()
        local = LocalStore(context: container.mainContext, ownerId: uid, now: { [unowned self] in self.now })
        sync = SyncService(remote: remote, local: local, email: email, now: { [unowned self] in self.now })
    }

    override func tearDown() async throws {
        container = nil
        remote = nil
        local = nil
        sync = nil
    }

    // MARK: - Pull

    func testFirstLoginDownloadsEverythingAndStoresLocally() async throws {
        remote.simulateRemoteWrite(category: Fixtures.remoteCategory(id: "c1"))
        remote.simulateRemoteWrite(expense: Fixtures.remoteExpense(id: "e1", categoryId: "c1"))
        remote.simulateRemoteWrite(expense: Fixtures.remoteExpense(id: "e2"))

        let result = try await sync.pull()

        XCTAssertEqual(result, .initialLoad(applied: 3))
        XCTAssertEqual(remote.fetchChangesSinceValues, [nil], "first login must fetch everything")
        XCTAssertEqual(try local.expenses().map(\.id).sorted(), ["e1", "e2"])
        XCTAssertEqual(try local.customCategories().map(\.id), ["c1"])
        XCTAssertEqual(try local.pendingCount(), 0)
        XCTAssertTrue(try XCTUnwrap(local.syncState()).initialSyncDone)
    }

    func testSecondPullWithoutServerChangesDoesNotDownload() async throws {
        remote.simulateRemoteWrite(expense: Fixtures.remoteExpense(id: "e1"))
        _ = try await sync.pull()

        let result = try await sync.pull()

        XCTAssertEqual(result, .upToDate)
        XCTAssertEqual(remote.fetchChangesSinceValues.count, 1, "only the meta document may be read")
        XCTAssertEqual(remote.fetchMetaCount, 2)
    }

    func testPullDownloadsOnlyDeltaWhenServerTimestampMoved() async throws {
        remote.simulateRemoteWrite(expense: Fixtures.remoteExpense(id: "e1"))
        _ = try await sync.pull()
        let firstModified = try XCTUnwrap(local.syncState()?.lastServerModified)

        remote.simulateRemoteWrite(expense: Fixtures.remoteExpense(id: "e2", title: "Dinner"))
        let result = try await sync.pull()

        XCTAssertEqual(result, .updated(applied: 1))
        XCTAssertEqual(remote.fetchChangesSinceValues.last ?? nil, firstModified)
        XCTAssertEqual(try local.expenses().count, 2)
    }

    func testAccountWithoutServerDataMarksInitialSyncDone() async throws {
        let result = try await sync.pull()

        XCTAssertEqual(result, .noRemoteData)
        XCTAssertTrue(try XCTUnwrap(local.syncState()).initialSyncDone)
        XCTAssertTrue(remote.fetchChangesSinceValues.isEmpty)
    }

    func testRemoteTombstoneHidesLocalExpense() async throws {
        remote.simulateRemoteWrite(expense: Fixtures.remoteExpense(id: "e1"))
        _ = try await sync.pull()

        remote.simulateRemoteWrite(expense: Fixtures.remoteExpense(id: "e1", updatedAt: Fixtures.base.addingTimeInterval(60), isDeleted: true))
        _ = try await sync.pull()

        XCTAssertTrue(try local.expenses().isEmpty)
        try local.purgeSyncedTombstones()
        XCTAssertNil(try local.expense(id: "e1"), "synced tombstones are purged")
    }

    // MARK: - Conflicts (last-write-wins)

    func testNewerLocalEditWinsOverOlderServerCopy() async throws {
        remote.simulateRemoteWrite(expense: Fixtures.remoteExpense(id: "e1", title: "Server v1"))
        _ = try await sync.pull()

        // Offline edit on this device at t+100.
        now = Fixtures.base.addingTimeInterval(100)
        let expense = try XCTUnwrap(local.expense(id: "e1"))
        try local.updateExpense(expense, with: Fixtures.validated(title: "Local v2"), latitude: nil, longitude: nil)

        // Another device wrote an older edit (t+50).
        remote.simulateRemoteWrite(expense: Fixtures.remoteExpense(id: "e1", title: "Server v2", updatedAt: Fixtures.base.addingTimeInterval(50)))
        _ = try await sync.pull()

        let merged = try XCTUnwrap(local.expense(id: "e1"))
        XCTAssertEqual(merged.title, "Local v2")
        XCTAssertTrue(merged.isPending, "local change must still be pushed")
    }

    func testNewerServerCopyWinsOverOlderLocalEdit() async throws {
        remote.simulateRemoteWrite(expense: Fixtures.remoteExpense(id: "e1", title: "Server v1"))
        _ = try await sync.pull()

        now = Fixtures.base.addingTimeInterval(50)
        let expense = try XCTUnwrap(local.expense(id: "e1"))
        try local.updateExpense(expense, with: Fixtures.validated(title: "Local v2"), latitude: nil, longitude: nil)

        remote.simulateRemoteWrite(expense: Fixtures.remoteExpense(id: "e1", title: "Server v2", updatedAt: Fixtures.base.addingTimeInterval(100)))
        _ = try await sync.pull()

        let merged = try XCTUnwrap(local.expense(id: "e1"))
        XCTAssertEqual(merged.title, "Server v2")
        XCTAssertFalse(merged.isPending)
    }

    // MARK: - Push

    func testOfflineWritesStayPendingUntilPushed() async throws {
        _ = try await sync.pull()
        try local.addExpense(Fixtures.validated(), latitude: nil, longitude: nil)
        XCTAssertEqual(try local.pendingCount(), 1)

        let pushed = try await sync.pushPending()

        XCTAssertEqual(pushed, 1)
        XCTAssertEqual(try local.pendingCount(), 0)
        XCTAssertEqual(remote.expenses.count, 1)
    }

    func testPushFailureKeepsChangesPending() async throws {
        try local.addExpense(Fixtures.validated(), latitude: nil, longitude: nil)
        remote.shouldFail = true

        do {
            _ = try await sync.pushPending()
            XCTFail("push should throw")
        } catch {}

        XCTAssertEqual(try local.pendingCount(), 1)
        XCTAssertTrue(remote.expenses.isEmpty)
    }

    func testDeletePushesTombstoneAndHidesRecord() async throws {
        let expense = try local.addExpense(Fixtures.validated(), latitude: nil, longitude: nil)
        _ = try await sync.pushPending()

        try local.deleteExpense(expense)
        XCTAssertTrue(try local.expenses().isEmpty)
        _ = try await sync.pushPending()

        XCTAssertEqual(remote.expenses[expense.id]?.isDeleted, true)
        XCTAssertEqual(try local.pendingCount(), 0)
    }

    func testTargetedPushSkipsOtherPendingChangesButIncludesTheirCategory() async throws {
        let category = try local.addCategory(name: "Coffee", iconName: "cup.and.saucer.fill", colorHex: "#A2845E")
        let first = try local.addExpense(Fixtures.validated(title: "Kept local"), latitude: nil, longitude: nil)
        let second = try local.addExpense(Fixtures.validated(title: "Uploaded", categoryId: category.id), latitude: nil, longitude: nil)

        _ = try await sync.pushPending(expenseIds: [second.id])

        XCTAssertEqual(remote.pushedExpenseIds.last, [second.id])
        XCTAssertEqual(remote.pushedCategoryIds.last, [category.id], "referenced pending category goes along")
        XCTAssertTrue(try XCTUnwrap(local.expense(id: first.id)).isPending)
    }

    func testDeletingCategoryMovesExpensesToOther() async throws {
        let category = try local.addCategory(name: "Coffee", iconName: "cup.and.saucer.fill", colorHex: "#A2845E")
        let expense = try local.addExpense(Fixtures.validated(categoryId: category.id), latitude: nil, longitude: nil)

        let moved = try local.deleteCategory(category)

        XCTAssertEqual(moved, [expense.id])
        XCTAssertEqual(try XCTUnwrap(local.expense(id: expense.id)).categoryId, DefaultCategories.otherId)
        XCTAssertTrue(try local.customCategories().isEmpty)
    }

    // MARK: - Multiple accounts on one device

    func testLocalDataIsIsolatedPerAccountAndKeptAfterSignOut() async throws {
        try local.addExpense(Fixtures.validated(title: "A's expense"), latitude: nil, longitude: nil)

        let otherStore = LocalStore(context: container.mainContext, ownerId: "user-b")
        XCTAssertTrue(try otherStore.expenses().isEmpty, "user B must not see user A's data")

        // "Signing in again" as A creates a new store over the same container.
        let againAsA = LocalStore(context: container.mainContext, ownerId: uid)
        XCTAssertEqual(try againAsA.expenses().map(\.title), ["A's expense"])
    }

    func testPrepareAccountUpdatesEmailForSameUid() throws {
        try local.prepareAccount(email: "Old@Example.com")
        try local.prepareAccount(email: "new@example.com")

        XCTAssertEqual(try XCTUnwrap(local.syncState()).email, "new@example.com")
    }
}
