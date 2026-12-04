import Foundation

/// Storage constraints only, never physiological or clinical thresholds.
@MainActor
enum MeasurementValidation {
    static func validate(_ measurement: Measurement) throws {
        try UserDataContext.validateDocumentID(measurement.id)
        try UserDataContext.validateDocumentID(measurement.deviceId)
        guard measurement.schemaVersion == 1,
              measurement.timestamp.timeIntervalSince1970.isFinite,
              (-62_135_596_800...253_402_300_799).contains(measurement.timestamp.timeIntervalSince1970),
              !measurement.metrics.isEmpty, measurement.metrics.count <= 8 else {
            throw DataServiceError.invalidInput("This measurement has invalid metadata or an unsupported metric payload.")
        }
        for (key, metric) in measurement.metrics {
            guard key.range(of: "^[A-Za-z][A-Za-z0-9_]{0,63}$", options: .regularExpression) != nil,
                  metric.value.isFinite, !metric.unit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, metric.unit.utf8.count <= 32 else {
                throw DataServiceError.invalidInput("Each metric needs a stable name, a finite numeric value, and an explicit unit.")
            }
        }
    }
}
