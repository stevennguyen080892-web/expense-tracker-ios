import Foundation
import Observation

/// UI state for syncing: connectivity, pending changes, the "sync now?" prompt.
@Observable
@MainActor
final class SyncViewModel {
    private(set) var isOnline = false
    private(set) var isSyncing = false
    private(set) var pendingCount = 0
    private(set) var lastSyncedAt: Date?
    /// Incremented whenever server data changed local records; views reload on change.
    private(set) var dataVersion = 0

    var showSyncPrompt = false
    var errorMessage: String?
    var statusMessage: String?

    @ObservationIgnored private let service: SyncService
    @ObservationIgnored private let local: LocalStore

    init(service: SyncService, local: LocalStore) {
        self.service = service
        self.local = local
        refreshStatus()
    }

    func refreshStatus() {
        pendingCount = (try? local.pendingCount()) ?? 0
        lastSyncedAt = (try? local.syncState())?.lastSyncedAt
    }

    // MARK: - Connectivity

    /// Call on appear and on every connectivity change.
    func handleConnectivity(isOnline online: Bool) {
        let becameOnline = online && !isOnline
        isOnline = online
        guard becameOnline else { return }
        Task { await didBecomeOnline() }
    }

    /// Pull silently (only downloads when the server timestamp moved),
    /// then ask before uploading changes that were made offline.
    private func didBecomeOnline() async {
        await pull()
        refreshStatus()
        if pendingCount > 0 {
            showSyncPrompt = true
        }
    }

    // MARK: - Actions

    func pull() async {
        guard isOnline, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let result = try await service.pull()
            handle(result)
        } catch {
            errorMessage = "Couldn't refresh from the server. \(error.localizedDescription)"
        }
        refreshStatus()
    }

    /// Upload everything pending, then download what changed elsewhere.
    func syncNow() async {
        guard isOnline else {
            errorMessage = "You're offline. Your changes are saved on this device and can be synced when you're back online."
            return
        }
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let pushed = try await service.pushPending()
            let result = try await service.pull()
            handle(result)
            if pushed > 0 {
                statusMessage = "Synced \(pushed) change\(pushed == 1 ? "" : "s")"
            }
            dataVersion += 1
        } catch {
            errorMessage = "Sync failed. Your changes are kept on this device. \(error.localizedDescription)"
        }
        refreshStatus()
    }

    /// Called after every local write.
    /// Online: the written records are uploaded right away (only those, so changes the user chose
    /// to keep local with "Later" are not uploaded behind their back).
    /// Offline: they stay pending until the next "back online" prompt.
    func didWriteLocally(expenseIds: Set<String> = [], categoryIds: Set<String> = []) {
        refreshStatus()
        guard isOnline else { return }
        Task {
            do {
                try await service.pushPending(expenseIds: expenseIds, categoryIds: categoryIds)
            } catch {
                // Stays pending; the user is asked again on the next reconnect.
            }
            refreshStatus()
        }
    }

    private func handle(_ result: PullResult) {
        switch result {
        case .initialLoad(let applied):
            if applied > 0 { statusMessage = "Downloaded \(applied) item\(applied == 1 ? "" : "s") from the cloud" }
            dataVersion += 1
        case .updated(let applied):
            if applied > 0 {
                statusMessage = "Updated \(applied) item\(applied == 1 ? "" : "s") from the cloud"
                dataVersion += 1
            }
        case .upToDate, .noRemoteData:
            break
        }
    }
}
