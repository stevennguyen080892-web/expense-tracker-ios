import Foundation
import FirebaseAuth

final class FirebaseAuthService: AuthServicing {
    private var auth: Auth { Auth.auth() }

    var currentUser: AuthUser? {
        auth.currentUser.map { AuthUser(uid: $0.uid, email: $0.email ?? "") }
    }

    func signIn(email: String, password: String) async throws -> AuthUser {
        do {
            let result = try await auth.signIn(withEmail: email, password: password)
            return AuthUser(uid: result.user.uid, email: result.user.email ?? email)
        } catch {
            throw Self.map(error)
        }
    }

    func signUp(email: String, password: String) async throws -> AuthUser {
        do {
            let result = try await auth.createUser(withEmail: email, password: password)
            return AuthUser(uid: result.user.uid, email: result.user.email ?? email)
        } catch {
            throw Self.map(error)
        }
    }

    func signOut() throws {
        do {
            try auth.signOut()
        } catch {
            throw Self.map(error)
        }
    }

    func sendPasswordReset(email: String) async throws {
        do {
            try await auth.sendPasswordReset(withEmail: email)
        } catch {
            throw Self.map(error)
        }
    }

    /// Maps Firebase errors to user-facing messages (FirebaseAuth 11+, where `AuthErrorCode` is an Int enum).
    static func map(_ error: Error) -> AuthFailure {
        let nsError = error as NSError
        guard nsError.domain == "FIRAuthErrorDomain", let code = AuthErrorCode(rawValue: nsError.code) else {
            return .unknown(error.localizedDescription)
        }
        switch code {
        case .invalidEmail:
            return .invalidEmail
        case .wrongPassword, .userNotFound, .invalidCredential:
            return .wrongCredentials
        case .emailAlreadyInUse:
            return .emailAlreadyInUse
        case .weakPassword:
            return .weakPassword
        case .networkError:
            return .network
        case .tooManyRequests:
            return .tooManyRequests
        case .userDisabled:
            return .userDisabled
        default:
            return .unknown(error.localizedDescription)
        }
    }
}
