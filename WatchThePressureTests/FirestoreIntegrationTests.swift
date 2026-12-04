import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import Foundation
import Testing
@testable import WatchThePressure

/// Explicitly opt in through the shared scheme's WTP_FIREBASE_EMULATORS build setting.
/// Normal test runs skip this test rather than pretending an absent emulator passed.
@MainActor
struct FirestoreIntegrationTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["WTP_FIREBASE_EMULATORS"] == "1"),
          .timeLimit(.minutes(1)))
    func accountOnboardingMeasurementPersistenceAndRestoration() async throws {
        let path = try #require(Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"))
        let options = try #require(FirebaseOptions(contentsOfFile: path))
        options.projectID = "demo-watchthepressure"
        let name = "integration-\(UUID().uuidString)"
        FirebaseApp.configure(name: name, options: options)
        let app = try #require(FirebaseApp.app(name: name))
        let firebaseAuth = Auth.auth(app: app)
        firebaseAuth.useEmulator(withHost: "127.0.0.1", port: 9195)
        let database = Firestore.firestore(app: app)
        let settings = database.settings
        settings.host = "127.0.0.1:8185"
        settings.isSSLEnabled = false
        settings.cacheSettings = MemoryCacheSettings()
        database.settings = settings
        let context = UserDataContext(database: database, currentUID: { firebaseAuth.currentUser?.uid })
        let users = UserService(context: context)
        let devices = DeviceService(context: context)
        let auth = AuthService(auth: firebaseAuth)
        let measurements = MeasurementService(context: context)
        let email = "\(UUID().uuidString.lowercased())@example.test"
        let password = "Emulator-test-password-42"

        // Services reject unauthenticated access before any Firestore query.
        await #expect(throws: (any Error).self) { try await users.fetchProfile() }
        try await auth.createAccount(email: email, password: password)
        let uid = try #require(firebaseAuth.currentUser?.uid)
        #expect(uid != email)
        await #expect(throws: (any Error).self) { try await auth.createAccount(email: email, password: password) }
        await #expect(throws: (any Error).self) { try await auth.createAccount(email: "invalid-email", password: password) }
        #expect(firebaseAuth.currentUser?.uid == uid)
        let root = UserSessionViewModel(users: users, expectedUID: uid)
        await root.load()
        #expect(root.state == .needsOnboarding)

        let form = OnboardingViewModel(users: users)
        form.firstName = "Alex"
        form.age = "30"
        form.sex = .preferNotToSay
        form.heightFeet = "5"
        form.heightInches = "7"
        form.weightPounds = "154"
        let profile = try #require(await form.submit())
        #expect(profile.uid == uid)
        root.accept(profile)
        #expect(root.state == .ready(profile))

        // Retry creation with different input must not overwrite the first profile.
        let replacement = ProfileInput(firstName: "Replacement", age: 40, sex: .female, height: 180, weight: 80)
        #expect(try await users.createProfile(replacement) == profile)
        let edited = try await users.updateProfile(replacement)
        #expect(edited.firstName == "Replacement")
        #expect(edited.createdAt == profile.createdAt)

        let savedDevice = try await devices.saveDevice(DeviceInput(deviceId: "simulated-record", status: .registered,
                                                                   firmwareVersion: nil, lastSeen: nil, source: .simulated))
        #expect(savedDevice.firmwareVersion == nil && savedDevice.lastSeen == nil)
        #expect(try await devices.fetchDevices() == [savedDevice])
        let updatedDevice = try await devices.saveDevice(DeviceInput(deviceId: "simulated-record", status: .inactive,
                                                                     firmwareVersion: nil, lastSeen: nil, source: .simulated))
        #expect(updatedDevice.status == .inactive && updatedDevice.createdAt == savedDevice.createdAt)
        #expect(try await devices.fetchDevice(id: "missing") == nil)

        // The exact dashboard action generates, registers the simulated record and saves.
        let dashboard = DashboardViewModel(uid: uid, service: measurements, devices: devices,
            source: SimulatedMeasurementSource(metricGenerator: {
                ["newResearchMetric": MetricValue(value: 2.5, unit: "example-unit")]
            }))
        dashboard.start()
        for _ in 0..<200 {
            if dashboard.feed?.isFromCache == false { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(dashboard.measurements.isEmpty)
        await dashboard.generateAndSave()
        #expect(dashboard.saveError == nil && dashboard.pendingMeasurement == nil)
        for _ in 0..<200 {
            if dashboard.measurements.count == 1 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let firstMeasurement = try #require(dashboard.latestMeasurement)
        #expect(firstMeasurement.source == .simulated)
        #expect(firstMeasurement.metrics["newResearchMetric"]?.value == 2.5)
        #expect(try await measurements.fetchLatestMeasurement() == firstMeasurement)
        let physicalLabel = WatchThePressure.Measurement(measurementId: "physical-client-fixture",
            deviceId: firstMeasurement.deviceId, timestamp: firstMeasurement.timestamp, source: .device,
            signalQuality: nil, metrics: firstMeasurement.metrics, schemaVersion: 1, createdAt: firstMeasurement.createdAt)
        await #expect(throws: DataServiceError.self) { try await measurements.saveMeasurement(physicalLabel) }
        // Retry readback is stable; no duplicate or replacement creation timestamp.
        #expect(try await measurements.saveMeasurement(firstMeasurement) == firstMeasurement)
        let developmentRecord = try #require(try await devices.fetchDevice(id: DevelopmentDevice.id))
        try await database.collection("users").document(uid).collection("devices").document(DevelopmentDevice.id).delete()
        await dashboard.generateAndSave()
        let recreatedRecord = try #require(try await devices.fetchDevice(id: DevelopmentDevice.id))
        #expect(recreatedRecord.source == .simulated && recreatedRecord.firmwareVersion == nil && recreatedRecord.lastSeen == nil)
        #expect(recreatedRecord.createdAt >= developmentRecord.createdAt)
        for _ in 0..<200 {
            if dashboard.measurements.count == 2 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(dashboard.measurements.count == 2)
        #expect((dashboard.measurements.first?.timestamp ?? .distantPast) >= (dashboard.measurements.last?.timestamp ?? .distantFuture))
        #expect(try await measurements.fetchMeasurements().count == 2)
        let conflicting = WatchThePressure.Measurement(measurementId: firstMeasurement.id,
            deviceId: firstMeasurement.deviceId, timestamp: firstMeasurement.timestamp, source: firstMeasurement.source,
            signalQuality: firstMeasurement.signalQuality,
            metrics: ["newResearchMetric": MetricValue(value: 99, unit: "example-unit")],
            schemaVersion: firstMeasurement.schemaVersion, createdAt: firstMeasurement.createdAt)
        await #expect(throws: (any Error).self) { try await measurements.saveMeasurement(conflicting) }
        #expect(try await measurements.fetchMeasurements().count == 2)
        let generatedIDs = Set(dashboard.measurements.map(\.id))
        dashboard.stop()
        #expect(dashboard.feed == nil)

        try auth.signOut()
        await #expect(throws: (any Error).self) { try await measurements.fetchMeasurements() }
        try await auth.signIn(email: email, password: password)
        let newRoot = UserSessionViewModel(users: UserService(context: context), expectedUID: uid)
        await newRoot.load()
        #expect(newRoot.state == .ready(edited))
        #expect(firebaseAuth.currentUser?.uid == uid)

        // Offline server reads surface errors rather than treating the profile as absent.
        try await database.disableNetwork()
        await #expect(throws: (any Error).self) { try await users.fetchProfile() }
        await #expect(throws: (any Error).self) { try await measurements.fetchMeasurements() }
        let offlineDashboard = DashboardViewModel(uid: uid, service: measurements, devices: devices,
                                                   source: SimulatedMeasurementSource())
        offlineDashboard.start()
        for _ in 0..<200 {
            if offlineDashboard.feed?.isFromCache == true { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(offlineDashboard.feed?.isFromCache == true)
        #expect(offlineDashboard.measurements.count == 2)
        offlineDashboard.stop()
        try await database.enableNetwork()
        // Recreate the SDK app with the same name WITHOUT signing out. Firebase must
        // reload the Keychain identity and a fresh server profile read must skip onboarding.
        try await database.terminate()
        let deleted = await withCheckedContinuation { continuation in
            app.delete { continuation.resume(returning: $0) }
        }
        #expect(deleted)
        FirebaseApp.configure(name: name, options: options)
        let restoredApp = try #require(FirebaseApp.app(name: name))
        let restoredFirebaseAuth = Auth.auth(app: restoredApp)
        restoredFirebaseAuth.useEmulator(withHost: "127.0.0.1", port: 9195)
        let restoredAuth = AuthService(auth: restoredFirebaseAuth)
        for _ in 0..<100 {
            if restoredAuth.session != .restoring { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(restoredAuth.session == .signedIn(AuthUser(id: uid, email: email)))
        let restoredDatabase = Firestore.firestore(app: restoredApp)
        let restoredSettings = restoredDatabase.settings
        restoredSettings.host = "127.0.0.1:8185"
        restoredSettings.isSSLEnabled = false
        restoredSettings.cacheSettings = MemoryCacheSettings()
        restoredDatabase.settings = restoredSettings
        let restoredContext = UserDataContext(database: restoredDatabase, currentUID: { restoredFirebaseAuth.currentUser?.uid })
        let restoredRoot = UserSessionViewModel(users: UserService(context: restoredContext), expectedUID: uid)
        await restoredRoot.load()
        #expect(restoredRoot.state == .ready(edited))
        let restoredMeasurements = MeasurementService(context: restoredContext)
        #expect(Set(try await restoredMeasurements.fetchMeasurements().map(\.id)) == generatedIDs)
        let restoredDashboard = DashboardViewModel(uid: uid, service: restoredMeasurements,
            devices: DeviceService(context: restoredContext), source: SimulatedMeasurementSource())
        restoredDashboard.start()
        for _ in 0..<200 {
            if restoredDashboard.measurements.count == 2 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(restoredDashboard.measurements.count == 2)
        restoredDashboard.stop()
        // Bounded live query + exact timestamp/document-ID pagination with equal dates.
        let batch = restoredDatabase.batch()
        for index in 0..<220 {
            let id = String(format: "page-%03d", index)
            let ref = restoredDatabase.collection("users").document(uid).collection("measurements").document(id)
            batch.setData(["measurementId": id, "deviceId": DevelopmentDevice.id,
                "timestamp": Timestamp(seconds: 1000, nanoseconds: 0), "source": "simulated",
                "signalQuality": NSNull(), "metrics": ["custom": ["value": 2.5, "unit": "test-only"]],
                "metricKeys": ["custom"], "schemaVersion": 1, "createdAt": FieldValue.serverTimestamp()], forDocument: ref)
        }
        try await batch.commit()
        restoredDashboard.start()
        for _ in 0..<200 {
            if restoredDashboard.feed?.isFromCache == false && restoredDashboard.measurements.count == 100 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let live = try #require(restoredDashboard.feed)
        #expect(live.measurements.count == 100 && live.hasMore)
        #expect(try await restoredMeasurements.fetchMeasurements().count == 100)
        var allIDs = live.measurements.map(\.id)
        var cursor = try #require(live.nextCursor)
        let wrongCursor = MeasurementCursor(ownerUID: "other", seconds: cursor.seconds,
                                           nanoseconds: cursor.nanoseconds, measurementId: cursor.measurementId)
        await #expect(throws: DataServiceError.self) { try await restoredMeasurements.fetchMeasurementPage(after: wrongCursor) }
        for expectedCount in [50, 50, 22] {
            let page = try await restoredMeasurements.fetchMeasurementPage(after: cursor)
            #expect(page.measurements.count == expectedCount && page.invalidCount == 0)
            allIDs += page.measurements.map(\.id)
            cursor = try #require(page.nextCursor)
            if expectedCount == 22 { #expect(!page.hasMore) }
        }
        #expect(allIDs.count == 222 && Set(allIDs).count == 222)
        #expect(try await restoredMeasurements.fetchMeasurementPage(after: cursor).measurements.isEmpty)
        restoredDashboard.stop()
        // Test-only Admin bypass is confined to a loopback demo-project REST fixture.
        // A malformed imported record must be reported, never crash or imply empty history.
        let fixtureURL = try #require(URL(string: "http://127.0.0.1:8185/v1/projects/demo-watchthepressure/databases/(default)/documents/users/\(uid)/measurements/malformed-fixture"))
        var request = URLRequest(url: fixtureURL)
        request.httpMethod = "PATCH"
        request.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["fields": [
            "measurementId": ["stringValue": "malformed-fixture"],
            "deviceId": ["stringValue": DevelopmentDevice.id],
            "timestamp": ["timestampValue": "2099-01-01T00:00:00Z"],
            "source": ["stringValue": "simulated"],
            "schemaVersion": ["integerValue": "1"],
            "createdAt": ["timestampValue": "2026-01-01T00:00:00Z"],
            "metrics": ["mapValue": ["fields": ["bad": ["mapValue": ["fields": [
                "value": ["stringValue": "invalid numeric field"], "unit": ["stringValue": "test"]
            ]]]]]]
        ]])
        let (_, fixtureResponse) = try await URLSession.shared.data(for: request)
        #expect((fixtureResponse as? HTTPURLResponse)?.statusCode == 200)
        let damagedPage = try await restoredMeasurements.fetchMeasurementPage(after: nil)
        #expect(damagedPage.invalidCount == 1 && damagedPage.measurements.count == 49)
        await #expect(throws: DataServiceError.self) { try await restoredMeasurements.fetchMeasurements() }
        restoredDashboard.start()
        for _ in 0..<200 {
            if restoredDashboard.feed?.invalidCount == 1 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(restoredDashboard.feed?.invalidCount == 1 && restoredDashboard.measurements.count == 99)
        restoredDashboard.stop()
        try restoredAuth.signOut()
        try await restoredAuth.createAccount(email: "\(UUID().uuidString.lowercased())@example.test", password: password)
        let secondUID = try #require(restoredFirebaseAuth.currentUser?.uid)
        #expect(secondUID != uid)
        await #expect(throws: (any Error).self) {
            try await restoredDatabase.collection("users").document(uid).getDocument(source: .server)
        }
        await #expect(throws: (any Error).self) {
            try await restoredDatabase.collection("users").document(uid).collection("measurements").getDocuments(source: .server)
        }
        #expect(try await restoredMeasurements.fetchMeasurements().isEmpty)
        try restoredAuth.signOut()
        try await restoredDatabase.terminate()
        await withCheckedContinuation { continuation in
            restoredApp.delete { _ in continuation.resume() }
        }
    }
}
