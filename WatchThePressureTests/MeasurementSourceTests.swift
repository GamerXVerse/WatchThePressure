import Foundation
import Testing
@testable import WatchThePressure

@MainActor
struct MeasurementSourceTests {
    @Test func developmentDeviceIsClearlyLocalAndSimulated() {
        let date = Date(timeIntervalSince1970: 1000)
        let device = DevelopmentDevice.representation(at: date)
        #expect(device.deviceId == DevelopmentDevice.id)
        #expect(device.source == .simulated && device.status == .registered)
        #expect(device.firmwareVersion == nil && device.lastSeen == nil)
        #expect(device.createdAt == date)
    }

    @Test func stoppedSourceRejectsGenerationAndStopIsIdempotent() {
        let source = SimulatedMeasurementSource()
        #expect(!source.isRunning && source.latestMeasurement == nil)
        #expect(throws: MeasurementSourceError.notRunning) { try source.generateMeasurement() }
        source.stop()
        source.stop()
        #expect(!source.isRunning && source.latestMeasurement == nil)
    }

    @Test func streamDeliversStandardizedSyntheticSample() async throws {
        let date = Date(timeIntervalSince1970: 1000)
        let source = SimulatedMeasurementSource(now: { date }, makeID: { "test-measurement" })
        let stream = try await source.start()
        var iterator = stream.makeAsyncIterator()
        #expect(source.isRunning && source.latestMeasurement == nil)
        let generated = try source.generateMeasurement()
        #expect(try await iterator.next() == generated)
        #expect(source.latestMeasurement == generated)
        #expect(generated.measurementId == "test-measurement")
        #expect(generated.deviceId == DevelopmentDevice.id)
        #expect(generated.timestamp == date && generated.createdAt == date)
        #expect(generated.source == .simulated && generated.signalQuality == .unknown)
        #expect(generated.metrics.count == 3)
        #expect(generated.metrics.values.allSatisfy { $0.value.isFinite && !$0.unit.isEmpty })
        #expect(try JSONDecoder().decode(Measurement.self, from: JSONEncoder().encode(generated)) == generated)
        source.stop()
        #expect(try await iterator.next() == nil)
        #expect(!source.isRunning && source.latestMeasurement == nil)
    }

    @Test func activeStartIsRejectedAndStoppedSourceCanRestart() async throws {
        let source = SimulatedMeasurementSource()
        let first = try await source.start()
        await #expect(throws: MeasurementSourceError.alreadyRunning) { try await source.start() }
        source.stop()
        var firstIterator = first.makeAsyncIterator()
        #expect(try await firstIterator.next() == nil)
        let second = try await source.start()
        var secondIterator = second.makeAsyncIterator()
        let sample = try source.generateMeasurement()
        #expect(try await secondIterator.next() == sample)
        source.stop()
    }

    @Test func repeatedGenerationHasUniqueIDsAndBoundedLatestBuffer() async throws {
        let source = SimulatedMeasurementSource()
        let stream = try await source.start()
        var ids = Set<String>()
        for _ in 0..<500 {
            let sample = try source.generateMeasurement()
            #expect(sample.source == .simulated)
            ids.insert(sample.id)
        }
        #expect(ids.count == 500)
        var iterator = stream.makeAsyncIterator()
        #expect(try await iterator.next() == source.latestMeasurement)
        source.stop()
        #expect(try await iterator.next() == nil)
    }

    @Test func additionalMetricsNeedNoModelOrConsumerChanges() async throws {
        let metrics = ["research_example": MetricValue(value: 2.25, unit: "example-unit"),
                       "second_observation": MetricValue(value: 10, unit: "dimensionless")]
        let source = SimulatedMeasurementSource(metricGenerator: { metrics })
        let stream = try await source.start()
        var iterator = stream.makeAsyncIterator()
        let sample = try source.generateMeasurement()
        #expect(sample.metrics == metrics)
        #expect(sample.metrics["systolic"] == nil)
        #expect(try await iterator.next()?.metrics == metrics)
        source.stop()
    }

    @Test func invalidSamplesDoNotUpdateLatestOrCrash() async throws {
        for metrics in [[:], ["bad": MetricValue(value: .nan, unit: "unit")],
                        ["bad": MetricValue(value: .infinity, unit: "unit")],
                        ["bad": MetricValue(value: 1, unit: " ")],
                        [" ": MetricValue(value: 1, unit: "unit")]] {
            let source = SimulatedMeasurementSource(metricGenerator: { metrics })
            let stream = try await source.start()
            withExtendedLifetime(stream) {
                #expect(throws: MeasurementSourceError.invalidMeasurement) { try source.generateMeasurement() }
                #expect(source.latestMeasurement == nil)
                source.stop()
            }
        }
    }

    @Test(.timeLimit(.minutes(1))) func cancelingConsumerStopsSourceAndOldTerminationDoesNotStopRestart() async throws {
        let source = SimulatedMeasurementSource()
        let stream = try await source.start()
        let consumer = Task {
            for try await _ in stream { }
        }
        consumer.cancel()
        _ = try? await consumer.value
        try await waitUntil { !source.isRunning }
        #expect(source.latestMeasurement == nil)
        let intermediate = try await source.start()
        source.stop()
        let restarted = try await source.start()
        // Give the previous stream's queued termination cleanup time to run.
        for _ in 0..<10 { await Task.yield() }
        #expect(source.isRunning)
        var intermediateIterator = intermediate.makeAsyncIterator()
        #expect(try await intermediateIterator.next() == nil)
        var iterator = restarted.makeAsyncIterator()
        let sample = try source.generateMeasurement()
        #expect(try await iterator.next() == sample)
        source.stop()
    }

    @Test func invalidDeviceIdentifierCannotStart() async {
        let source = SimulatedMeasurementSource(deviceId: "other/device")
        await #expect(throws: MeasurementSourceError.invalidDeviceID) { try await source.start() }
        #expect(!source.isRunning)
    }

    @Test(.timeLimit(.minutes(1))) func viewModelUsesStreamAndClearsPreviewOnStop() async throws {
        let device = DevelopmentDevice.representation()
        let source = SimulatedMeasurementSource(deviceId: device.id)
        let model = DevelopmentMeasurementViewModel(device: device, source: source)
        model.start()
        try await waitUntil { model.state == .running }
        model.generateTestMeasurement()
        try await waitUntil { model.latestMeasurement != nil }
        #expect(model.latestMeasurement == source.latestMeasurement)
        #expect(model.latestMeasurement?.source == .simulated)
        model.stop()
        #expect(model.state == .stopped && model.latestMeasurement == nil)
        #expect(!source.isRunning)
        model.generateTestMeasurement()
        #expect(model.errorMessage != nil)
    }

    @Test func stopBeforeStartupTaskRunsCannotLeaveSourceRunning() async throws {
        let source = SimulatedMeasurementSource()
        let model = DevelopmentMeasurementViewModel(device: DevelopmentDevice.representation(), source: source)
        model.start()
        model.stop()
        for _ in 0..<10 { await Task.yield() }
        #expect(!source.isRunning && model.state == .stopped)
        model.start()
        try await waitUntil { model.state == .running }
        model.stop()
    }

    @Test func physicalDeviceCannotBePresentedAsSimulator() {
        let date = Date(timeIntervalSince1970: 1000)
        let physical = Device(deviceId: "physical-record", status: .registered,
                              firmwareVersion: nil, lastSeen: nil, source: .physical,
                              schemaVersion: 1, createdAt: date, updatedAt: date)
        let model = DevelopmentMeasurementViewModel(device: physical,
                                                   source: SimulatedMeasurementSource(deviceId: physical.id))
        model.start()
        #expect(model.state == .stopped && model.errorMessage != nil)
    }

    @Test func measurementPayloadContainsNoRiskOutput() async throws {
        let source = SimulatedMeasurementSource()
        let stream = try await source.start()
        defer { withExtendedLifetime(stream) {} }
        let sample = try source.generateMeasurement()
        let payload = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(sample)) as? [String: Any])
        #expect(Set(payload.keys) == ["measurementId", "deviceId", "timestamp", "source", "signalQuality", "metrics", "schemaVersion", "createdAt"])
        source.stop()
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw WaitError.timedOut
    }
    private enum WaitError: Error { case timedOut }
}
