import Foundation

struct AuthUser: Equatable {
    let uid: String
    let email: String
}

enum AuthFailure: LocalizedError, Equatable {
    case invalidEmail
    case wrongCredentials
    case emailAlreadyInUse
    case weakPassword
    case network
    case tooManyRequests
    case userDisabled
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .invalidEmail: return "The email address is not valid."
        case .wrongCredentials: return "Incorrect email or password."
        case .emailAlreadyInUse: return "An account with this email already exists."
        case .weakPassword: return "The password is too weak."
        case .network: return "No internet connection. Signing in for the first time requires a connection."
        case .tooManyRequests: return "Too many attempts. Please try again later."
        case .userDisabled: return "This account has been disabled."
        case .unknown(let message): return message
        }
    }
}

/// Abstraction over Firebase Auth so view models can be tested without Firebase.
protocol AuthServicing {
    /// Restored from the Keychain by Firebase, so it is available offline after the first login.
    var currentUser: AuthUser? { get }
    func signIn(email: String, password: String) async throws -> AuthUser
    func signUp(email: String, password: String) async throws -> AuthUser
    func signOut() throws
    func sendPasswordReset(email: String) async throws
}
