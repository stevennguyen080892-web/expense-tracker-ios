import Foundation
import SwiftData
import Observation

/// Everything that exists only while an account is signed in.
@MainActor
final class UserSession {
    let user: AuthUser
    let local: LocalStore
    let sync: SyncViewModel

    init(user: AuthUser, context: ModelContext, remote: RemoteStore) {
        let store = LocalStore(context: context, ownerId: user.uid)
        // Local data is kept after sign-out; here it is matched to the account that just signed in.
        try? store.prepareAccount(email: user.email)
        try? store.purgeSyncedTombstones()

        self.user = user
        self.local = store
        self.sync = SyncViewModel(
            service: SyncService(remote: remote, local: store, email: user.email),
            local: store
        )
    }
}

@Observable
@MainActor
final class SessionViewModel {
    enum State {
        case missingConfiguration
        case signedOut
        case signedIn(UserSession)
    }

    private(set) var state: State = .missingConfiguration
    let network: NetworkMonitor

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let auth: AuthServicing?
    @ObservationIgnored private let remote: RemoteStore?

    init(container: ModelContainer, auth: AuthServicing?, remote: RemoteStore?, network: NetworkMonitor) {
        self.container = container
        self.auth = auth
        self.remote = remote
        self.network = network

        guard auth != nil, remote != nil else { return }
        // Firebase restores the session from the Keychain, so this also works offline.
        if let user = auth?.currentUser {
            state = .signedIn(makeSession(for: user))
        } else {
            state = .signedOut
        }
    }

    var currentSession: UserSession? {
        if case .signedIn(let session) = state { return session }
        return nil
    }

    func signIn(email: String, password: String) async throws {
        guard let auth else { return }
        let user = try await auth.signIn(email: normalize(email), password: password)
        state = .signedIn(makeSession(for: user))
    }

    func signUp(email: String, password: String) async throws {
        guard let auth, let remote else { return }
        let user = try await auth.signUp(email: normalize(email), password: password)
        // Not fatal: the meta document is also created by the first push.
        try? await remote.createUserMeta(uid: user.uid, email: user.email.lowercased())
        state = .signedIn(makeSession(for: user))
    }

    func sendPasswordReset(email: String) async throws {
        try await auth?.sendPasswordReset(email: normalize(email))
    }

    /// Local data (including unsynced changes) stays on the device for the next login.
    func signOut() throws {
        try auth?.signOut()
        state = .signedOut
    }

    private func makeSession(for user: AuthUser) -> UserSession {
        UserSession(user: user, context: container.mainContext, remote: remote!)
    }

    private func normalize(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
