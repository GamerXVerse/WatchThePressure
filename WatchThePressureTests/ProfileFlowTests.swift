import Foundation
import Testing
@testable import WatchThePressure

@MainActor
struct ProfileFlowTests {
    private let uid = "test-user"

    @Test func missingProfileRequiresOnboarding() async {
        let model = UserSessionViewModel(users: StubUsers(), expectedUID: uid)
        await model.load()
        #expect(model.state == .needsOnboarding)
    }

    @Test func existingProfileSkipsOnboardingAcrossNewViewModels() async {
        let users = StubUsers()
        users.profile = sampleProfile(uid: uid)
        for _ in 0..<2 {
            let model = UserSessionViewModel(users: users, expectedUID: uid)
            await model.load()
            #expect(model.state == .ready(sampleProfile(uid: uid)))
        }
    }

    @Test func readFailureShowsRetryInsteadOfOnboarding() async {
        let users = StubUsers()
        users.failure = DataServiceError.unauthenticated
        let model = UserSessionViewModel(users: users, expectedUID: uid)
        await model.load()
        guard case .failed(let message) = model.state else {
            Issue.record("Failed read incorrectly changed routing")
            return
        }
        #expect(message.contains("log in"))
        users.failure = nil
        users.profile = sampleProfile(uid: uid)
        await model.load()
        #expect(model.state == .ready(sampleProfile(uid: uid)))
    }

    @Test func anotherUsersProfileIsNeverDisplayed() async {
        let users = StubUsers()
        users.profile = sampleProfile(uid: "other-user")
        let model = UserSessionViewModel(users: users, expectedUID: uid)
        await model.load()
        #expect(model.state == .failed(DataServiceError.sessionChanged.localizedDescription))
    }

    @Test func invalidOnboardingNeverWrites() async {
        let users = StubUsers()
        let model = populatedForm(users)
        for badAge in ["", "30.5", "0", "131", "not a number"] {
            model.age = badAge
            #expect(await model.submit() == nil)
        }
        model.age = "30"
        for badValue in ["NaN", "inf", "-1", "170garbage", ""] {
            model.heightFeet = badValue
            #expect(await model.submit() == nil)
        }
        model.heightFeet = "5"
        model.heightInches = "7"
        model.sex = nil
        #expect(await model.submit() == nil)
        #expect(users.createCalls == 0)
        #expect(model.errorMessage != nil)
        #expect(!model.isSaving)
    }

    @Test func validatedOnboardingSavesAndAdvancesRoot() async {
        let users = StubUsers()
        let model = populatedForm(users)
        model.firstName = "  Alex  "
        model.weightPounds = "155.4"
        let result = await model.submit()
        #expect(users.savedInput?.firstName == "Alex")
        #expect(abs((users.savedInput?.weight ?? 0) - 70.488254298) < 0.000001)
        #expect(abs((users.savedInput?.height ?? 0) - 170.18) < 0.000001)
        #expect(users.createCalls == 1)
        #expect(!model.isSaving && model.errorMessage == nil)
        let root = UserSessionViewModel(users: users, expectedUID: uid)
        if let result { root.accept(result) } else { Issue.record("Expected saved profile") }
        #expect(root.state == .ready(sampleProfile(uid: uid)))
    }

    @Test func invalidUSUnitsNeverWrite() async {
        let users = StubUsers()
        let model = populatedForm(users)
        for inches in ["", "-1", "12", "NaN", "inf", "7garbage"] {
            model.heightInches = inches
            #expect(await model.submit() == nil)
            #expect(model.errorMessage?.contains("feet and inches") == true)
        }
        model.heightInches = "7"
        for pounds in ["", "0", "-1", "9999", "NaN", "inf", "154garbage"] {
            model.weightPounds = pounds
            #expect(await model.submit() == nil)
            #expect(model.errorMessage?.contains("pounds") == true)
        }
        #expect(users.createCalls == 0)
    }

    @Test func zeroAdditionalInchesIsValid() async {
        let users = StubUsers()
        let model = populatedForm(users)
        model.heightFeet = "6"
        model.heightInches = "0"
        #expect(await model.submit() != nil)
        #expect(abs((users.savedInput?.height ?? 0) - 182.88) < 0.000001)
    }

    @Test func existingMetricProfilesDisplayUSUnitsAndNormalizeRounding() {
        #expect(ProfileUnits.height(170) == "5 ft 7 in")
        #expect(ProfileUnits.height(182.85) == "6 ft 0 in")
        #expect(ProfileUnits.weight(70.30681735) == "155 lb")
        #expect(ProfileUnits.height(.infinity) == "Unavailable")
        #expect(ProfileUnits.weight(.nan) == "Unavailable")
    }

    @Test func writeFailureRetainsInputAndAllowsRetry() async {
        let users = StubUsers()
        users.failure = URLError(.notConnectedToInternet)
        let model = populatedForm(users)
        #expect(await model.submit() == nil)
        #expect(model.errorMessage?.contains("internet") == true)
        #expect(model.firstName == "Alex")
        #expect(!model.isSaving)
        users.failure = nil
        #expect(await model.submit() != nil)
        #expect(users.createCalls == 2)
        #expect(model.errorMessage == nil)
    }

    @Test func duplicateOnboardingSubmissionDoesNotWriteTwice() async {
        let users = StubUsers()
        users.shouldSuspend = true
        let model = populatedForm(users)
        let first = Task { await model.submit() }
        while users.pending == nil { await Task.yield() }
        #expect(model.isSaving)
        #expect(await model.submit() == nil)
        #expect(users.createCalls == 1)
        users.pending?.resume()
        users.pending = nil
        #expect(await first.value != nil)
        #expect(!model.isSaving)
    }

    @Test func profileSanityValidationRejectsControlCharactersAndNonfiniteValues() {
        for input in [
            ProfileInput(firstName: "Alex\nName", age: 30, sex: .male, height: 170, weight: 70),
            ProfileInput(firstName: "Alex", age: 30, sex: .female, height: .infinity, weight: 70),
            ProfileInput(firstName: "Alex", age: 30, sex: .intersex, height: 170, weight: .nan)
        ] {
            #expect(throws: (any Error).self) { try input.validated() }
        }
    }

    @Test func documentIdentifiersCannotEscapeOwnerSubtree() {
        for invalid in ["", ".", "..", "other/record", "__reserved__", String(repeating: "a", count: 129)] {
            #expect(throws: (any Error).self) { try UserDataContext.validateDocumentID(invalid) }
        }
        #expect(throws: Never.self) { try UserDataContext.validateDocumentID("valid-device-id") }
    }

    @Test func flexibleMeasurementRoundTripsNewMetricNamesAndUnits() throws {
        let original = Measurement(measurementId: "m1", deviceId: "d1", timestamp: Date(timeIntervalSince1970: 1000),
                                   source: .simulated, signalQuality: .unknown,
                                   metrics: ["research_example": MetricValue(value: 2.5, unit: "example-unit")],
                                   schemaVersion: 1, createdAt: Date(timeIntervalSince1970: 1001))
        let data = try JSONEncoder().encode(original)
        #expect(try JSONDecoder().decode(Measurement.self, from: data) == original)
    }

    private func populatedForm(_ users: StubUsers) -> OnboardingViewModel {
        let model = OnboardingViewModel(users: users)
        model.firstName = "Alex"
        model.age = "30"
        model.sex = .preferNotToSay
        model.heightFeet = "5"
        model.heightInches = "7"
        model.weightPounds = "155.4"
        return model
    }
}

@MainActor
private final class StubUsers: UserServicing {
    var profile: UserProfile?
    var failure: (any Error)?
    var createCalls = 0
    var savedInput: ProfileInput?
    var shouldSuspend = false
    var pending: CheckedContinuation<Void, Never>?

    func fetchProfile() async throws -> UserProfile? {
        if let failure { throw failure }
        return profile
    }
    func createProfile(_ input: ProfileInput) async throws -> UserProfile {
        createCalls += 1
        savedInput = input
        if shouldSuspend { await withCheckedContinuation { pending = $0 } }
        if let failure { throw failure }
        let result = sampleProfile(uid: "test-user")
        profile = result
        return result
    }
    func updateProfile(_ input: ProfileInput) async throws -> UserProfile {
        try await createProfile(input)
    }
}

private func sampleProfile(uid: String) -> UserProfile {
    UserProfile(uid: uid, firstName: "Alex", age: 30, sex: .preferNotToSay, height: 170,
                weight: 70.5, heightUnit: "cm", weightUnit: "kg", schemaVersion: 1,
                createdAt: Date(timeIntervalSince1970: 1000), updatedAt: Date(timeIntervalSince1970: 1000))
}
