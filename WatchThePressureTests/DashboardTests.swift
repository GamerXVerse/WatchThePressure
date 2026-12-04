import FirebaseFirestore
import Foundation
import Testing
@testable import WatchThePressure

@MainActor
struct DashboardTests {
    @Test func sharedObserverStartsOnceAndIsRemovedOnStopAndRetry() async throws {
        let service = FakeMeasurements()
        let model = makeModel(service)
        model.start()
        model.start()
        #expect(service.listeners.count == 1)
        service.emit([])
        try await waitUntil { !model.isLoading }
        #expect(model.measurements.isEmpty)
        model.retryObservation()
        #expect(service.listeners.count == 2 && service.listeners[0].removeCount == 1)
        model.stop()
        #expect(service.listeners[1].removeCount == 1)
        #expect(model.feed == nil && model.measurements.isEmpty)
    }

    @Test func releasingAccountModelRemovesListener() async throws {
        let service = FakeMeasurements()
        var model: DashboardViewModel? = makeModel(service)
        model?.start()
        let wasReleased = { [weak model] in model == nil }
        model = nil
        try await waitUntil { service.listeners.first?.removeCount == 1 }
        #expect(wasReleased())
    }

    @Test func backgroundResumeRestartsOneListenerAndPreservesExactRetry() async throws {
        let service = FakeMeasurements()
        service.failSave = true
        let model = makeModel(service)
        model.start()
        await model.generateAndSave()
        let pendingID = try #require(model.pendingMeasurement?.id)
        model.suspend()
        #expect(service.listeners.first?.removeCount == 1)
        #expect(model.pendingMeasurement?.id == pendingID)
        model.start()
        model.start()
        #expect(service.listeners.count == 2)
        service.failSave = false
        await model.generateAndSave()
        #expect(service.saved.last?.id == pendingID)
        model.stop()
        #expect(model.saveStatus == nil && model.saveError == nil && model.pendingMeasurement == nil)
    }

    @Test func saveUsesExactSampleAndUIOnlyChangesThroughFeed() async throws {
        let service = FakeMeasurements()
        let devices = FakeDevices()
        let model = makeModel(service, devices: devices)
        model.start()
        service.emit([])
        try await waitUntil { !model.isLoading }
        await model.generateAndSave()
        #expect(service.saved.count == 1)
        #expect(service.saved[0].source == .simulated)
        #expect(devices.record?.source == .simulated)
        #expect(model.latestMeasurement == nil) // no optimistic fake cloud success
        #expect(model.saveStatus != nil && model.pendingMeasurement == nil)
        service.emit(service.saved)
        try await waitUntil { model.measurements.count == 1 }
        #expect(model.latestMeasurement?.id == service.saved[0].id)
        model.stop()
    }

    @Test func failedSaveRetriesSameIDWithoutRegenerating() async throws {
        let service = FakeMeasurements()
        service.failSave = true
        let model = makeModel(service)
        model.start()
        await model.generateAndSave()
        let original = try #require(model.pendingMeasurement)
        #expect(model.saveError != nil && !model.isSaving)
        service.failSave = false
        await model.generateAndSave()
        #expect(service.saved.count == 2)
        #expect(service.saved[0].id == original.id && service.saved[1].id == original.id)
        #expect(model.pendingMeasurement == nil && model.saveError == nil)
        model.stop()
    }

    @Test func duplicateRequestsDoNotSaveTwiceAndStopDiscardsLateCompletion() async throws {
        let service = FakeMeasurements()
        service.suspendSave = true
        let model = makeModel(service)
        model.start()
        let first = Task { await model.generateAndSave() }
        try await waitUntil { service.pending != nil }
        await model.generateAndSave()
        #expect(service.saved.count == 1)
        model.stop()
        service.pending?.resume()
        service.pending = nil
        await first.value
        #expect(model.feed == nil && model.pendingMeasurement == nil)
        #expect(!model.isSaving && model.saveStatus == nil)
    }

    @Test func observationFailureAndWrongOwnerCannotBecomeEmptySuccess() async throws {
        let service = FakeMeasurements()
        let model = makeModel(service)
        model.start()
        service.continuation?.finish(throwing: URLError(.notConnectedToInternet))
        try await waitUntil { model.loadError != nil }
        #expect(model.feed == nil && !model.isLoading)
        model.retryObservation()
        service.emit([], owner: "another-user")
        try await waitUntil { model.loadError != nil }
        #expect(model.feed == nil)
        model.stop()
    }

    @Test func unauthenticatedObserverHasActionableError() {
        let service = FakeMeasurements()
        service.startError = DataServiceError.unauthenticated
        let model = makeModel(service)
        model.start()
        #expect(model.loadError?.contains("log in") == true)
        #expect(!model.isLoading)
        model.stop()
    }

    @Test func cachedEmptySnapshotIsIdentifiedAsCache() async throws {
        let service = FakeMeasurements()
        let model = makeModel(service)
        model.start()
        service.emit([], cache: true)
        try await waitUntil { model.feed != nil }
        #expect(model.feed?.isFromCache == true)
        #expect(model.measurements.isEmpty)
        model.stop()
    }

    @Test func generationFailureDoesNotAttemptCloudWrite() async throws {
        let service = FakeMeasurements()
        let source = SimulatedMeasurementSource(metricGenerator: { [:] })
        let model = DashboardViewModel(uid: "test-user", service: service, devices: FakeDevices(), source: source)
        model.start()
        await model.generateAndSave()
        #expect(service.saved.isEmpty && model.pendingMeasurement == nil)
        #expect(model.saveError != nil && !model.isSaving)
        model.stop()
    }

    @Test func invalidGeneratedStoragePayloadNeverCreatesDeviceOrPendingRetry() async {
        let service = FakeMeasurements()
        let devices = FakeDevices()
        let source = SimulatedMeasurementSource(metricGenerator: { ["bad key": MetricValue(value: 1, unit: "test")] })
        let model = DashboardViewModel(uid: "test-user", service: service, devices: devices, source: source)
        model.start()
        await model.generateAndSave()
        #expect(model.saveError != nil && model.pendingMeasurement == nil)
        #expect(service.saved.isEmpty && devices.record == nil)
        model.stop()
    }
    @Test func deviceDateOutsideFirestoreRangeIsRejectedBeforeSDKConversion() {
        let input = DeviceInput(deviceId: "simulator", status: .registered, firmwareVersion: nil,
                                lastSeen: Date(timeIntervalSince1970: 1e100), source: .simulated)
        #expect(throws: DataServiceError.self) { try input.validate() }
    }

    @Test func chartSelectionSeparatesUnitsAndToleratesMissingOrInvalidMetrics() {
        let measurements = [sample("m1", metrics: ["researchMetric": MetricValue(value: 2, unit: "unit-a")]),
                            sample("m2", metrics: ["researchMetric": MetricValue(value: 3, unit: "unit-b")]),
                            sample("m3", metrics: ["other": MetricValue(value: 4, unit: "unit-a")]),
                            sample("m4", metrics: ["researchMetric": MetricValue(value: .nan, unit: "unit-a")])]
        #expect(MetricChartData.series(in: measurements).count == 3)
        let points = MetricChartData.points(in: measurements, series: MetricSeries(name: "researchMetric", unit: "unit-a"))
        #expect(points.count == 1 && points[0].value == 2)
    }

    @Test func invalidStorageMetricsAreRejectedWithoutClinicalThresholds() {
        #expect(throws: Never.self) {
            try MeasurementValidation.validate(sample("m1", metrics: ["arbitrary": MetricValue(value: -1e12, unit: "example")]))
        }
        for metrics in [[:], ["bad key": MetricValue(value: 1, unit: "example")],
                        ["valid": MetricValue(value: .infinity, unit: "example")],
                        ["valid": MetricValue(value: 1, unit: " ")]] {
            #expect(throws: (any Error).self) { try MeasurementValidation.validate(sample("m1", metrics: metrics)) }
        }
    }

    private func makeModel(_ service: FakeMeasurements, devices: FakeDevices? = nil) -> DashboardViewModel {
        DashboardViewModel(uid: "test-user", service: service, devices: devices ?? FakeDevices(), source: SimulatedMeasurementSource())
    }
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw TestError.timeout
    }
}

@MainActor
private final class FakeMeasurements: MeasurementServicing {
    var listeners: [FakeListener] = []
    var continuation: AsyncThrowingStream<MeasurementFeed, Error>.Continuation?
    var saved: [WatchThePressure.Measurement] = []
    var failSave = false
    var suspendSave = false
    var startError: (any Error)?
    var pending: CheckedContinuation<Void, Never>?
    func saveMeasurement(_ measurement: WatchThePressure.Measurement) async throws -> WatchThePressure.Measurement {
        saved.append(measurement)
        if suspendSave { await withCheckedContinuation { pending = $0 } }
        if failSave { throw URLError(.notConnectedToInternet) }
        return measurement
    }
    func fetchMeasurements() async throws -> [WatchThePressure.Measurement] { saved }
    func fetchMeasurementPage(after cursor: MeasurementCursor?) async throws -> MeasurementPage {
        MeasurementPage(ownerUID: "test-user", measurements: saved, nextCursor: nil, hasMore: false, invalidCount: 0)
    }
    func fetchLatestMeasurement() async throws -> WatchThePressure.Measurement? { saved.first }
    func observeMeasurements() throws -> MeasurementObservation {
        if let startError { throw startError }
        let pair = AsyncThrowingStream<MeasurementFeed, Error>.makeStream()
        continuation = pair.continuation
        let listener = FakeListener()
        listeners.append(listener)
        let owner = MeasurementObservation(updates: pair.stream, continuation: pair.continuation)
        owner.attach(listener)
        pair.continuation.onTermination = { [weak owner] _ in
            Task { @MainActor [weak owner] in owner?.cancel() }
        }
        return owner
    }
    func emit(_ measurements: [WatchThePressure.Measurement], owner: String = "test-user", cache: Bool = false) {
        continuation?.yield(MeasurementFeed(ownerUID: owner, measurements: measurements, isFromCache: cache,
                                            pendingCount: 0, invalidCount: 0))
    }
}
nonisolated private final class FakeListener: NSObject, ListenerRegistration {
    var removeCount = 0
    func remove() { removeCount += 1 }
}
@MainActor
private final class FakeDevices: DeviceServicing {
    var record: Device?
    func fetchDevices() async throws -> [Device] { record.map { [$0] } ?? [] }
    func fetchDevice(id: String) async throws -> Device? { record?.id == id ? record : nil }
    func saveDevice(_ input: DeviceInput) async throws -> Device {
        let date = Date(timeIntervalSince1970: 1000)
        let result = Device(deviceId: input.deviceId, status: input.status, firmwareVersion: nil, lastSeen: nil,
                            source: input.source, schemaVersion: 1, createdAt: date, updatedAt: date)
        record = result
        return result
    }
}
private enum TestError: Error { case timeout }
private func sample(_ id: String, metrics: [String: MetricValue]) -> WatchThePressure.Measurement {
    Measurement(measurementId: id, deviceId: DevelopmentDevice.id, timestamp: Date(timeIntervalSince1970: 1000),
                source: .simulated, signalQuality: nil, metrics: metrics, schemaVersion: 1,
                createdAt: Date(timeIntervalSince1970: 1000))
}
