import Foundation

/// Emits one explicitly synthetic sample per request. No timer or background collection.
@MainActor
final class SimulatedMeasurementSource: OnDemandMeasurementSource {
    let deviceId: String
    private(set) var isRunning = false
    private(set) var latestMeasurement: Measurement?

    private let metricGenerator: () -> [String: MetricValue]
    private let now: () -> Date
    private let makeID: () -> String
    private var sessionID: UUID?
    private var continuation: AsyncThrowingStream<Measurement, Error>.Continuation?

    init(
        deviceId: String = DevelopmentDevice.id,
        metricGenerator: @escaping () -> [String: MetricValue] = SimulatedMeasurementSource.exampleMetrics,
        now: @escaping () -> Date = Date.init,
        makeID: @escaping () -> String = { UUID().uuidString }
    ) {
        self.deviceId = deviceId
        self.metricGenerator = metricGenerator
        self.now = now
        self.makeID = makeID
    }

    func start() async throws -> AsyncThrowingStream<Measurement, Error> {
        guard !isRunning else { throw MeasurementSourceError.alreadyRunning }
        guard !deviceId.isEmpty, !deviceId.contains("/") else {
            throw MeasurementSourceError.invalidDeviceID
        }
        let token = UUID()
        let pair = AsyncThrowingStream<Measurement, Error>.makeStream(bufferingPolicy: .bufferingNewest(1))
        pair.continuation.onTermination = { [weak self] _ in
            Task { @MainActor [weak self] in
                // Cancellation from an old stream must not stop a restarted session.
                guard self?.sessionID == token else { return }
                self?.stop()
            }
        }
        sessionID = token
        continuation = pair.continuation
        latestMeasurement = nil
        isRunning = true
        return pair.stream
    }

    func stop() {
        sessionID = nil
        isRunning = false
        latestMeasurement = nil
        let oldContinuation = continuation
        continuation = nil
        oldContinuation?.finish()
    }

    @discardableResult
    func generateMeasurement() throws -> Measurement {
        guard isRunning, let continuation else { throw MeasurementSourceError.notRunning }
        let metrics = metricGenerator()
        let date = now()
        let id = makeID()
        guard !id.isEmpty, !id.contains("/"), date.timeIntervalSince1970.isFinite,
              !metrics.isEmpty,
              metrics.allSatisfy({ key, metric in
                  !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  && metric.value.isFinite
                  && !metric.unit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              }) else {
            throw MeasurementSourceError.invalidMeasurement
        }
        let measurement = Measurement(
            measurementId: id, deviceId: deviceId, timestamp: date,
            source: .simulated, signalQuality: .unknown, metrics: metrics,
            schemaVersion: 1, createdAt: date
        )
        // createdAt is local generation time here; Task 4 assigns server ingestion time
        // when persisting. No write or risk assessment occurs in this source.
        switch continuation.yield(measurement) {
        case .terminated:
            stop()
            throw MeasurementSourceError.notRunning
        case .enqueued, .dropped:
            latestMeasurement = measurement
            return measurement
        @unknown default:
            stop()
            throw MeasurementSourceError.notRunning
        }
    }

    /// Arbitrary independent development ranges, not medical limits, distributions,
    /// sensor specifications or a physiological model. These keys are replaceable.
    nonisolated static func exampleMetrics() -> [String: MetricValue] {
        [
            "heartRate": MetricValue(value: Double.random(in: 50...110), unit: "bpm"),
            "systolic": MetricValue(value: Double.random(in: 95...155), unit: "mmHg"),
            "diastolic": MetricValue(value: Double.random(in: 55...100), unit: "mmHg")
        ]
    }
}
