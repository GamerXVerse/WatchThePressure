import Foundation

/// Extensible numeric observations; keys/units are finalized with the research team.
/// Sources produce observations; persistence and clinical interpretation remain separate.
nonisolated struct Measurement: Codable, Equatable, Identifiable, Sendable {
    var id: String { measurementId }
    let measurementId: String
    let deviceId: String
    let timestamp: Date // acquisition time; separate from server ingestion time
    let source: MeasurementSourceType
    let signalQuality: SignalQuality?
    let metrics: [String: MetricValue]
    let schemaVersion: Int
    let createdAt: Date // transient creation time; persistence assigns server ingestion time
}

nonisolated struct MetricValue: Codable, Equatable, Sendable {
    let value: Double
    let unit: String // explicit unit, or a documented dimensionless unit
}

nonisolated enum MeasurementSourceType: String, Codable, Sendable {
    case simulated, device
}

/// No numerical quality thresholds are assumed before hardware validation.
nonisolated enum SignalQuality: String, Codable, Sendable {
    case unknown, acceptable, poor
}
