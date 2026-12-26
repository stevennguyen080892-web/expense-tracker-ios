import Foundation
import Observation

@Observable
@MainActor
final class AuthViewModel {
    enum Mode {
        case signIn, signUp
    }

    var mode: Mode = .signIn {
        didSet { clearMessages() }
    }
    var email = ""
    var password = ""
    var confirmPassword = ""

    private(set) var isLoading = false
    private(set) var emailError: String?
    private(set) var passwordError: String?
    private(set) var confirmError: String?
    var errorMessage: String?
    var infoMessage: String?

    @ObservationIgnored private let session: SessionViewModel

    init(session: SessionViewModel) {
        self.session = session
    }

    var title: String { mode == .signIn ? "Welcome back" : "Create account" }
    var primaryButtonTitle: String { mode == .signIn ? "Sign In" : "Sign Up" }

    func submit() async {
        guard validate() else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            switch mode {
            case .signIn: try await session.signIn(email: email, password: password)
            case .signUp: try await session.signUp(email: email, password: password)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func resetPassword() async {
        emailError = CredentialsValidator.emailError(email)
        guard emailError == nil else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try await session.sendPasswordReset(email: email)
            infoMessage = "If an account exists for this email, a reset link has been sent."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func validate() -> Bool {
        clearMessages()
        emailError = CredentialsValidator.emailError(email)
        switch mode {
        case .signIn:
            // Only presence is checked: old accounts may predate the stricter rule.
            passwordError = password.isEmpty ? "Password is required." : nil
        case .signUp:
            passwordError = CredentialsValidator.passwordError(password)
            confirmError = CredentialsValidator.confirmError(password: password, confirm: confirmPassword)
        }
        return emailError == nil && passwordError == nil && confirmError == nil
    }

    private func clearMessages() {
        emailError = nil
        passwordError = nil
        confirmError = nil
        errorMessage = nil
        infoMessage = nil
    }
}
