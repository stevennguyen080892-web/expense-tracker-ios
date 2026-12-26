import SwiftUI

struct SettingsView: View {
    let userSession: UserSession

    @Environment(SessionViewModel.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var showSignOutConfirm = false
    @State private var signOutError: String?

    var body: some View {
        let sync = userSession.sync

        NavigationStack {
            Form {
                Section("Account") {
                    LabeledContent("Email", value: userSession.user.email)
                }

                Section {
                    LabeledContent("Status", value: statusText(sync))
                    LabeledContent("Unsynced changes", value: "\(sync.pendingCount)")
                    LabeledContent(
                        "Last synced",
                        value: sync.lastSyncedAt?.formatted(.relative(presentation: .named)) ?? "Never"
                    )
                    Button {
                        Task { await sync.syncNow() }
                    } label: {
                        HStack {
                            Text("Sync Now")
                            if sync.isSyncing {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(!sync.isOnline || sync.isSyncing)
                } header: {
                    Text("Cloud Sync")
                } footer: {
                    Text("Data is stored on this device first. Changes made offline are uploaded after you confirm when the connection is back.")
                }

                Section {
                    NavigationLink {
                        CategoryListView(viewModel: CategoryViewModel(local: userSession.local, sync: sync))
                    } label: {
                        Label("Categories", systemImage: "square.grid.2x2")
                    }
                }

                Section {
                    Button("Sign Out", role: .destructive) {
                        showSignOutConfirm = true
                    }
                } footer: {
                    Text("Your data stays on this device and appears again when you sign in with the same account.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Sign out?", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
                Button("Sign Out", role: .destructive) {
                    do {
                        try session.signOut()
                    } catch {
                        signOutError = error.localizedDescription
                    }
                }
            } message: {
                if sync.pendingCount > 0 {
                    Text("\(sync.pendingCount) change\(sync.pendingCount == 1 ? " hasn't" : "s haven't") been uploaded yet. They stay on this device and can be synced the next time you sign in.")
                } else {
                    Text("Your data is kept on this device.")
                }
            }
            .alert(
                "Couldn't sign out",
                isPresented: Binding(get: { signOutError != nil }, set: { if !$0 { signOutError = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(signOutError ?? "")
            }
        }
    }

    private func statusText(_ sync: SyncViewModel) -> String {
        if sync.isSyncing { return "Syncing…" }
        if !sync.isOnline { return "Offline" }
        return sync.pendingCount > 0 ? "Changes waiting" : "Up to date"
    }
}
