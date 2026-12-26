import Foundation
import FirebaseCore
import FirebaseFirestore

enum FirebaseBootstrap {
    /// Configures Firebase when `GoogleService-Info.plist` is bundled.
    /// Returns `false` (app shows setup instructions) when it is missing or under unit tests.
    static func configureIfPossible() -> Bool {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return false
        }
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            return false
        }
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }

        // SwiftData is the single local source of truth, so Firestore's own disk cache is turned off.
        // Otherwise Firestore would queue offline writes by itself and bypass the "sync now?" prompt.
        let firestore = Firestore.firestore()
        let settings = firestore.settings
        settings.cacheSettings = MemoryCacheSettings()
        firestore.settings = settings
        return true
    }
}
