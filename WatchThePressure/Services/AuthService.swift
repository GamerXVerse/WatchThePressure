import Combine
import FirebaseAuth
import Foundation

@MainActor
protocol AuthServicing {
    func createAccount(email: String, password: String) async throws
    func signIn(email: String, password: String) async throws
    func signOut() throws
}

/// Firebase owns session persistence in its SDK/Keychain. Never persist passwords ourselves.
@MainActor
final class AuthService: ObservableObject, AuthServicing {
    @Published private(set) var session: AuthSession = .restoring

    private let auth: Auth
    private var listener: AuthStateDidChangeListenerHandle?

    init(auth: Auth = Auth.auth()) {
        self.auth = auth
        listener = auth.addStateDidChangeListener { [weak self] _, user in
            let identity = user.map { AuthUser(id: $0.uid, email: $0.email) }
            Task { @MainActor [weak self] in
                self?.session = identity.map(AuthSession.signedIn) ?? .signedOut
            }
        }
    }

    deinit {
        if let listener {
            auth.removeStateDidChangeListener(listener)
        }
    }

    func createAccount(email: String, password: String) async throws {
        _ = try await auth.createUser(withEmail: email, password: password)
    }

    func signIn(email: String, password: String) async throws {
        _ = try await auth.signIn(withEmail: email, password: password)
    }

    func signOut() throws {
        try auth.signOut()
    }
}
