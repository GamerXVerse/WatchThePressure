import Foundation
import Testing
@testable import WatchThePressure

@MainActor
struct AuthenticationViewModelTests {
    @Test func emptyCredentialsDoNotReachAuth() async {
        let auth = StubAuth()
        let model = AuthenticationViewModel(auth: auth)
        model.email = "   "
        await model.submit()
        #expect(auth.calls.isEmpty)
        #expect(model.errorMessage != nil)
        #expect(!model.isSubmitting)
    }

    @Test func mismatchedConfirmationDoesNotCreateAccount() async {
        let auth = StubAuth()
        let model = AuthenticationViewModel(auth: auth)
        model.mode = .createAccount
        model.email = "person@example.com"
        model.password = "example-password"
        model.passwordConfirmation = "different-password"
        await model.submit()
        #expect(auth.calls.isEmpty)
        #expect(model.errorMessage == "Passwords do not match.")
    }

    @Test func loginTrimsEmailButPreservesPassword() async {
        let auth = StubAuth()
        let model = AuthenticationViewModel(auth: auth)
        model.email = "  person@example.com\n"
        model.password = " password with spaces "
        await model.submit()
        #expect(auth.calls == [.login("person@example.com", " password with spaces ")])
        #expect(model.password.isEmpty)
        #expect(model.errorMessage == nil)
        #expect(!model.isSubmitting)
    }

    @Test func createAccountUsesCorrectOperationAndClearsPasswords() async {
        let auth = StubAuth()
        let model = AuthenticationViewModel(auth: auth)
        model.mode = .createAccount
        model.email = "person@example.com"
        model.password = "example-password"
        model.passwordConfirmation = model.password
        await model.submit()
        #expect(auth.calls == [.create("person@example.com", "example-password")])
        #expect(model.password.isEmpty && model.passwordConfirmation.isEmpty)
    }

    @Test func backendFailureAllowsRetryAndClearsPasswords() async {
        let auth = StubAuth()
        auth.shouldFail = true
        let model = AuthenticationViewModel(auth: auth)
        model.email = "person@example.com"
        model.password = "example-password"
        await model.submit()
        #expect(model.errorMessage != nil)
        #expect(!model.isSubmitting)
        #expect(model.password.isEmpty)
        auth.shouldFail = false
        model.password = "example-password"
        await model.submit()
        #expect(auth.calls.count == 2)
        #expect(model.errorMessage == nil)
    }

    @Test func inFlightRequestRejectsDuplicateSubmission() async {
        let auth = StubAuth()
        auth.shouldSuspend = true
        let model = AuthenticationViewModel(auth: auth)
        model.email = "person@example.com"
        model.password = "example-password"
        let first = Task { await model.submit() }
        // Let the first request enter the suspended auth dependency.
        while auth.pending == nil { await Task.yield() }
        #expect(model.isSubmitting)
        await model.submit()
        #expect(auth.calls.count == 1)
        auth.pending?.resume()
        auth.pending = nil
        await first.value
        #expect(!model.isSubmitting)
    }

    @Test func logoutFailureIsVisibleAndCanBeRetried() {
        let auth = StubAuth()
        auth.shouldFail = true
        let model = ApplicationViewModel(auth: auth)
        model.signOut()
        #expect(model.errorMessage != nil)
        auth.shouldFail = false
        model.signOut()
        #expect(model.errorMessage == nil)
        #expect(auth.logoutCalls == 2)
    }

    @Test func switchingModesClearsSensitiveFieldsAndFeedback() async {
        let model = AuthenticationViewModel(auth: StubAuth())
        await model.submit()
        #expect(model.errorMessage != nil)
        model.password = "sensitive"
        model.passwordConfirmation = "sensitive"
        model.resetFormFeedback()
        #expect(model.errorMessage == nil)
        #expect(model.password.isEmpty && model.passwordConfirmation.isEmpty)
    }
}

@MainActor
private final class StubAuth: AuthServicing {
    enum Call: Equatable {
        case login(String, String)
        case create(String, String)
    }
    enum Failure: Error { case unavailable }
    var calls: [Call] = []
    var logoutCalls = 0
    var shouldFail = false
    var shouldSuspend = false
    var pending: CheckedContinuation<Void, Never>?

    func createAccount(email: String, password: String) async throws {
        calls.append(.create(email, password))
        try await complete()
    }
    func signIn(email: String, password: String) async throws {
        calls.append(.login(email, password))
        try await complete()
    }
    func signOut() throws {
        logoutCalls += 1
        if shouldFail { throw Failure.unavailable }
    }
    private func complete() async throws {
        if shouldSuspend {
            await withCheckedContinuation { pending = $0 }
        }
        if shouldFail { throw Failure.unavailable }
    }
}
