import Combine

@MainActor
final class ApplicationViewModel: ObservableObject {
    @Published private(set) var errorMessage: String?
    private let auth: any AuthServicing

    init(auth: any AuthServicing) {
        self.auth = auth
    }

    func signOut() {
        errorMessage = nil
        do {
            try auth.signOut()
        } catch {
            errorMessage = AuthErrorMessage.message(for: error)
        }
    }
}
