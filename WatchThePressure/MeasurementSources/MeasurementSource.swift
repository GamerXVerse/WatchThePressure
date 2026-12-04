import Foundation

/// Source boundary only: no persistence, medical interpretation or UI dependencies.
/// One consumer owns each session. Consumers subscribe before requesting observations.
@MainActor
protocol MeasurementSource: AnyObject {
    var deviceId: String { get }
    var isRunning: Bool { get }
    var latestMeasurement: Measurement? { get }

    /// Starts a new session, returning a bounded stream. Starting an active session throws.
    /// Future hardware sources may throw startup errors or terminate the stream with an error.
    func start() async throws -> AsyncThrowingStream<Measurement, Error>

    /// Idempotent. Ends the current stream and clears the source's latest observation.
    func stop()
}

/// Development-only capability; real hardware sources need not implement this protocol.
@MainActor
protocol OnDemandMeasurementSource: MeasurementSource {
    @discardableResult
    func generateMeasurement() throws -> Measurement
}

enum MeasurementSourceError: LocalizedError {
    case alreadyRunning
    case notRunning
    case invalidDeviceID
    case invalidMeasurement

    var errorDescription: String? {
        switch self {
        case .alreadyRunning: "The measurement source is already running."
        case .notRunning: "Start the simulator before generating a test measurement."
        case .invalidDeviceID: "The simulated device identifier is invalid."
        case .invalidMeasurement: "The synthetic sample has invalid metadata, values, or units."
        }
    }
}
