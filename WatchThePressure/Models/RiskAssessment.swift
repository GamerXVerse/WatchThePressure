import Foundation

/// Future output contract, not an evaluator or proof of clinical/backend validation.
/// Scales and category codes must be defined by a research-approved model contract.
nonisolated struct RiskAssessment: Codable, Equatable, Identifiable, Sendable {
    var id: String { assessmentId }
    let assessmentId: String
    let measurementIds: [String]
    let modelVersion: String
    let createdAt: Date
    let validity: AssessmentValidity
    let reasonCode: String?
    let signalQuality: SignalQuality?
    let riskScore: AssessmentValue?
    let riskLevel: String?
    let confidence: AssessmentValue?

    init(assessmentId: String, measurementIds: [String], modelVersion: String, createdAt: Date,
         validity: AssessmentValidity, reasonCode: String? = nil, signalQuality: SignalQuality? = nil,
         riskScore: AssessmentValue? = nil, riskLevel: String? = nil, confidence: AssessmentValue? = nil) throws {
        guard !assessmentId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !modelVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !measurementIds.isEmpty, Set(measurementIds).count == measurementIds.count,
              measurementIds.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              createdAt.timeIntervalSince1970.isFinite,
              [riskScore, confidence].compactMap({ $0 }).allSatisfy({
                  $0.value.isFinite && !$0.scaleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              }),
              riskLevel.map({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) ?? true,
              validity == .validated || (riskScore == nil && riskLevel == nil && confidence == nil) else {
            throw RiskEvaluationError.invalidAssessment
        }
        self.assessmentId = assessmentId
        self.measurementIds = measurementIds
        self.modelVersion = modelVersion
        self.createdAt = createdAt
        self.validity = validity
        self.reasonCode = reasonCode
        self.signalQuality = signalQuality
        self.riskScore = riskScore
        self.riskLevel = riskLevel
        self.confidence = confidence
    }

    private enum CodingKeys: String, CodingKey {
        case assessmentId, measurementIds, modelVersion, createdAt, validity, reasonCode,
             signalQuality, riskScore, riskLevel, confidence
    }
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(assessmentId: c.decode(String.self, forKey: .assessmentId),
                      measurementIds: c.decode([String].self, forKey: .measurementIds),
                      modelVersion: c.decode(String.self, forKey: .modelVersion),
                      createdAt: c.decode(Date.self, forKey: .createdAt),
                      validity: c.decode(AssessmentValidity.self, forKey: .validity),
                      reasonCode: c.decodeIfPresent(String.self, forKey: .reasonCode),
                      signalQuality: c.decodeIfPresent(SignalQuality.self, forKey: .signalQuality),
                      riskScore: c.decodeIfPresent(AssessmentValue.self, forKey: .riskScore),
                      riskLevel: c.decodeIfPresent(String.self, forKey: .riskLevel),
                      confidence: c.decodeIfPresent(AssessmentValue.self, forKey: .confidence))
    }
}

/// A status is descriptive data. A backend must verify provenance, not trust this flag.
nonisolated enum AssessmentValidity: String, Codable, Sendable {
    case unavailable, needsReview, validated
}

/// No assumed probability/percentage scale, range, calibration or medical thresholds.
nonisolated struct AssessmentValue: Codable, Equatable, Sendable {
    let value: Double
    let scaleIdentifier: String
}
