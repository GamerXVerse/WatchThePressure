import Foundation
import Testing
@testable import WatchThePressure

@MainActor
struct HistoryPaginationTests {
    @Test func olderPagesReplaceRatherThanAccumulate() async throws {
        let service = PagingService()
        let model = MeasurementHistoryViewModel(uid: "owner", service: service)
        await model.loadOlder(after: cursor("first"))
        #expect(model.page?.measurements.first?.id == "page-1")
        await model.loadOlder(after: cursor("next"))
        #expect(model.page?.measurements.map(\.id) == ["page-2"])
        #expect(service.requests == 2 && !model.isLoading)
        model.reset()
        #expect(model.page == nil && model.errorMessage == nil)
    }
    @Test func rapidRequestsAreSerializedAndResetDiscardsLateResults() async throws {
        let service = PagingService()
        service.suspend = true
        let model = MeasurementHistoryViewModel(uid: "owner", service: service)
        let task = Task { await model.loadOlder(after: cursor("first")) }
        for _ in 0..<100 {
            if service.waiter != nil { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        await model.loadOlder(after: cursor("second"))
        #expect(service.requests == 1)
        model.reset()
        service.waiter?.resume()
        await task.value
        #expect(model.page == nil && !model.isLoading)
    }
    @Test func wrongOwnerCursorOrResponseCannotDisplayPrivateData() async {
        let service = PagingService()
        let model = MeasurementHistoryViewModel(uid: "owner", service: service)
        await model.loadOlder(after: cursor("wrong", owner: "other"))
        #expect(service.requests == 0 && model.errorMessage != nil && model.page == nil)
        service.responseOwner = "other"
        await model.loadOlder(after: cursor("first"))
        #expect(model.errorMessage != nil && model.page == nil)
    }
    @Test func failedPagePreservesVisiblePageAndCanRetry() async {
        let service = PagingService()
        let model = MeasurementHistoryViewModel(uid: "owner", service: service)
        await model.loadOlder(after: cursor("first"))
        service.fail = true
        await model.loadOlder(after: cursor("next"))
        #expect(model.page?.measurements.first?.id == "page-1" && model.errorMessage != nil)
        service.fail = false
        await model.loadOlder(after: cursor("next"))
        #expect(model.page?.measurements.first?.id == "page-3" && model.errorMessage == nil)
    }
    private func cursor(_ id: String, owner: String = "owner") -> MeasurementCursor {
        MeasurementCursor(ownerUID: owner, seconds: 1000, nanoseconds: 0, measurementId: id)
    }
}
@MainActor
private final class PagingService: MeasurementServicing {
    var requests = 0
    var responseOwner = "owner"
    var fail = false
    var suspend = false
    var waiter: CheckedContinuation<Void, Never>?
    func fetchMeasurementPage(after cursor: MeasurementCursor?) async throws -> MeasurementPage {
        requests += 1
        if suspend { await withCheckedContinuation { waiter = $0 } }
        if fail { throw URLError(.notConnectedToInternet) }
        let m = WatchThePressure.Measurement(measurementId: "page-\(requests)", deviceId: "simulator",
            timestamp: Date(timeIntervalSince1970: 1000), source: .simulated, signalQuality: nil,
            metrics: ["custom": MetricValue(value: 1, unit: "test")], schemaVersion: 1,
            createdAt: Date(timeIntervalSince1970: 1000))
        return MeasurementPage(ownerUID: responseOwner, measurements: [m], nextCursor: cursor, hasMore: true, invalidCount: 0)
    }
    func saveMeasurement(_ measurement: WatchThePressure.Measurement) async throws -> WatchThePressure.Measurement { throw DataServiceError.invalidStoredData }
    func fetchMeasurements() async throws -> [WatchThePressure.Measurement] { throw DataServiceError.invalidStoredData }
    func fetchLatestMeasurement() async throws -> WatchThePressure.Measurement? { throw DataServiceError.invalidStoredData }
    func observeMeasurements() throws -> MeasurementObservation { throw DataServiceError.invalidStoredData }
}
