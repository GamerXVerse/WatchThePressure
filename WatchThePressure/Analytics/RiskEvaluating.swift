import Foundation

/// An ordered window, without choosing sampling, preprocessing, features or architecture.
/// Future research may replace/extend this with versioned signal or feature references.
nonisolated struct RiskEvaluationInput: Sendable {
    let measurements: [Measurement]

    init(measurements: [Measurement]) throws {
        guard !measurements.isEmpty, Set(measurements.map(\.id)).count == measurements.count,
              measurements.allSatisfy({ !$0.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw RiskEvaluationError.invalidInput
        }
        self.measurements = measurements
    }
}

/// Future ServerRiskEvaluator/CoreMLRiskEvaluator implement this seam.
/// Implementations must validate research-defined input requirements and provenance.
/// Simulated/client-labeled measurements are not evidence for a clinical assessment.
nonisolated protocol RiskEvaluating: Sendable {
    func evaluate(input: RiskEvaluationInput) async throws -> RiskAssessment
}

/// Explicitly unavailable; never returns fabricated scores or clinical categories.
nonisolated struct UnconfiguredRiskEvaluator: RiskEvaluating {
    func evaluate(input: RiskEvaluationInput) async throws -> RiskAssessment {
        throw RiskEvaluationError.notConfigured
    }
}

nonisolated enum RiskEvaluationError: Error, LocalizedError {
    case notConfigured, invalidInput, invalidAssessment
    var errorDescription: String? {
        switch self {
        case .notConfigured: "Risk analysis pending research validation."
        case .invalidInput: "The assessment input is unavailable or invalid."
        case .invalidAssessment: "The assessment could not be read."
        }
    }
}
