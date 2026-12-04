import Combine
import Foundation

@MainActor
final class AuthenticationViewModel: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case login = "Login"
        case createAccount = "Create Account"
        var id: Self { self }
    }

    @Published var mode: Mode = .login
    @Published var email = ""
    @Published var password = ""
    @Published var passwordConfirmation = ""
    @Published private(set) var isSubmitting = false
    @Published private(set) var errorMessage: String?

    private let auth: any AuthServicing

    init(auth: any AuthServicing) {
        self.auth = auth
    }

    func submit() async {
        guard !isSubmitting else { return }
        errorMessage = nil
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedEmail.isEmpty, !password.isEmpty else {
            errorMessage = "Enter your email address and password."
            return
        }
        if mode == .createAccount {
            guard password == passwordConfirmation else {
                errorMessage = "Passwords do not match."
                return
            }
        }
        // Firebase validates email format and the server-configured password policy.
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            switch mode {
            case .login:
                try await auth.signIn(email: normalizedEmail, password: password)
            case .createAccount:
                try await auth.createAccount(email: normalizedEmail, password: password)
            }
            clearSensitiveFields()
        } catch {
            errorMessage = AuthErrorMessage.message(for: error)
            clearSensitiveFields()
        }
    }

    func resetFormFeedback() {
        errorMessage = nil
        clearSensitiveFields()
    }

    private func clearSensitiveFields() {
        password = ""
        passwordConfirmation = ""
    }
}
