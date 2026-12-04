import Combine
import Foundation

@MainActor
final class UserSessionViewModel: ObservableObject {
    enum State: Equatable {
        case loading
        case needsOnboarding
        case ready(UserProfile)
        case failed(String)
    }
    @Published private(set) var state: State = .loading
    private let users: any UserServicing
    private let expectedUID: String
    private var isLoading = false

    init(users: any UserServicing, expectedUID: String) {
        self.users = users
        self.expectedUID = expectedUID
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        state = .loading
        defer { isLoading = false }
        do {
            let profile = try await users.fetchProfile()
            guard !Task.isCancelled else { return }
            if let profile { accept(profile) } else { state = .needsOnboarding }
        } catch {
            guard !Task.isCancelled else { return }
            state = .failed(DataErrorMessage.message(for: error))
        }
    }

    func accept(_ profile: UserProfile) {
        guard profile.uid == expectedUID else {
            state = .failed(DataServiceError.sessionChanged.localizedDescription)
            return
        }
        state = .ready(profile)
    }
}
