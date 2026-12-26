import Foundation
import Network
import Observation

/// Publishes connectivity changes on the main thread.
@Observable
final class NetworkMonitor {
    /// Starts as `false`; the first path update flips it to `true` when online,
    /// which is treated as a "came online" event (pull + sync prompt).
    private(set) var isOnline = false

    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private let queue = DispatchQueue(label: "ExpenseTracker.NetworkMonitor")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            DispatchQueue.main.async {
                guard let self, self.isOnline != online else { return }
                self.isOnline = online
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}
