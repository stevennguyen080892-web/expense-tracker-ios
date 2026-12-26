import SwiftUI

/// Signed-in root: wires connectivity to sync and hosts the sync alerts.
struct MainView: View {
    let userSession: UserSession
    @Environment(SessionViewModel.self) private var session
    @State private var listViewModel: ExpenseListViewModel

    init(userSession: UserSession) {
        self.userSession = userSession
        _listViewModel = State(initialValue: ExpenseListViewModel(local: userSession.local, sync: userSession.sync))
    }

    var body: some View {
        @Bindable var sync = userSession.sync

        ExpenseListView(viewModel: listViewModel, userSession: userSession)
            .task {
                listViewModel.reload()
                sync.handleConnectivity(isOnline: session.network.isOnline)
            }
            .onChange(of: session.network.isOnline) { _, isOnline in
                sync.handleConnectivity(isOnline: isOnline)
            }
            .onChange(of: sync.dataVersion) {
                listViewModel.reload()
            }
            .alert("You're back online", isPresented: $sync.showSyncPrompt) {
                Button("Sync Now") {
                    Task { await sync.syncNow() }
                }
                Button("Later", role: .cancel) {}
            } message: {
                Text("You have \(sync.pendingCount) change\(sync.pendingCount == 1 ? "" : "s") saved only on this device. Upload to the cloud now?")
            }
            .alert(
                "Sync",
                isPresented: Binding(
                    get: { sync.errorMessage != nil },
                    set: { if !$0 { sync.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(sync.errorMessage ?? "")
            }
    }
}
