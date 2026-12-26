import SwiftUI
import SwiftData

@main
struct ExpenseTrackerApp: App {
    private let container: ModelContainer
    @State private var session: SessionViewModel

    init() {
        let container: ModelContainer
        do {
            container = try ModelContainer(for: Expense.self, ExpenseCategory.self, SyncState.self)
        } catch {
            fatalError("Could not create the SwiftData container: \(error)")
        }
        self.container = container

        let firebaseReady = FirebaseBootstrap.configureIfPossible()
        _session = State(initialValue: SessionViewModel(
            container: container,
            auth: firebaseReady ? FirebaseAuthService() : nil,
            remote: firebaseReady ? FirestoreRemoteStore() : nil,
            network: NetworkMonitor()
        ))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    @Environment(SessionViewModel.self) private var session

    var body: some View {
        switch session.state {
        case .missingConfiguration:
            MissingConfigurationView()
        case .signedOut:
            AuthView(session: session)
        case .signedIn(let userSession):
            MainView(userSession: userSession)
                .id(userSession.user.uid)
        }
    }
}
