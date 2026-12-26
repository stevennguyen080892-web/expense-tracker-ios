import Foundation

/// Server-side storage. Implemented by `FirestoreRemoteStore`, mocked in tests.
///
/// Firestore layout:
/// ```
/// users/{uid}                    { email, lastModified }
/// users/{uid}/expenses/{id}      { ...fields, updatedAt, serverUpdatedAt, isDeleted }
/// users/{uid}/categories/{id}    { ...fields, updatedAt, serverUpdatedAt, isDeleted }
/// ```
protocol RemoteStore {
    /// One document read. `nil` when the user has never written anything.
    func fetchUserMeta(uid: String) async throws -> RemoteUserMeta?

    /// Documents whose `serverUpdatedAt` is strictly after `since`; everything when `since` is `nil`.
    /// Tombstones (`isDeleted == true`) are included so deletions propagate.
    func fetchChanges(uid: String, since: Date?) async throws -> RemoteChanges

    /// Writes the records and bumps `users/{uid}.lastModified` in the same batch.
    func push(uid: String, email: String, expenses: [RemoteExpense], categories: [RemoteCategory]) async throws

    /// Creates `users/{uid}` right after sign-up.
    func createUserMeta(uid: String, email: String) async throws
}
