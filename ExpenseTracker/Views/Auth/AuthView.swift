import SwiftUI

struct AuthView: View {
    @State private var viewModel: AuthViewModel
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case email, password, confirm
    }

    init(session: SessionViewModel) {
        _viewModel = State(initialValue: AuthViewModel(session: session))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    form
                    footer
                }
                .padding(24)
                // Keeps the form readable on iPad and in landscape.
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground))
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: "creditcard.and.123")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("Expense Tracker")
                .font(.largeTitle.bold())
            Text(viewModel.title)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 32)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                TextField("Email", text: $viewModel.email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .password }
                    .authFieldStyle()
                FieldError(message: viewModel.emailError)
            }

            VStack(alignment: .leading, spacing: 6) {
                SecureField("Password", text: $viewModel.password)
                    .textContentType(viewModel.mode == .signIn ? .password : .newPassword)
                    .focused($focusedField, equals: .password)
                    .submitLabel(viewModel.mode == .signIn ? .go : .next)
                    .onSubmit {
                        if viewModel.mode == .signUp {
                            focusedField = .confirm
                        } else {
                            Task { await viewModel.submit() }
                        }
                    }
                    .authFieldStyle()
                FieldError(message: viewModel.passwordError)
            }

            if viewModel.mode == .signUp {
                VStack(alignment: .leading, spacing: 6) {
                    SecureField("Confirm password", text: $viewModel.confirmPassword)
                        .textContentType(.newPassword)
                        .focused($focusedField, equals: .confirm)
                        .submitLabel(.go)
                        .onSubmit { Task { await viewModel.submit() } }
                        .authFieldStyle()
                    FieldError(message: viewModel.confirmError)
                    Text("At least \(CredentialsValidator.minPasswordLength) characters, with letters and numbers.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if let error = viewModel.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
            if let info = viewModel.infoMessage {
                Label(info, systemImage: "envelope.fill")
                    .font(.callout)
                    .foregroundStyle(.green)
            }

            Button {
                focusedField = nil
                Task { await viewModel.submit() }
            } label: {
                Group {
                    if viewModel.isLoading {
                        ProgressView().tint(.white)
                    } else {
                        Text(viewModel.primaryButtonTitle).bold()
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isLoading)

            if viewModel.mode == .signIn {
                Button("Forgot password?") {
                    Task { await viewModel.resetPassword() }
                }
                .font(.footnote)
                .frame(maxWidth: .infinity)
                .disabled(viewModel.isLoading)
            }
        }
        .animation(.default, value: viewModel.mode)
    }

    private var footer: some View {
        HStack {
            Text(viewModel.mode == .signIn ? "Don't have an account?" : "Already have an account?")
                .foregroundStyle(.secondary)
            Button(viewModel.mode == .signIn ? "Sign Up" : "Sign In") {
                viewModel.mode = viewModel.mode == .signIn ? .signUp : .signIn
            }
            .bold()
        }
        .font(.callout)
    }
}

private extension View {
    func authFieldStyle() -> some View {
        padding(12)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
    }
}
