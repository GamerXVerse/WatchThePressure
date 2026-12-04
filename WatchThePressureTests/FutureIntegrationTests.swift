import Foundation
import Testing
@testable import WatchThePressure

nonisolated struct FutureIntegrationTests {
    @Test func inputSupportsOrderedMultipleObservationsWithoutFixedMetrics() throws {
        let newer = sample("new", value: 3)
        let older = sample("old", value: 2)
        let input = try RiskEvaluationInput(measurements: [newer, older])
        #expect(input.measurements.map(\.id) == ["new", "old"])
        #expect(input.measurements[0].metrics["researchDefined"]?.unit == "test-only")
        #expect(throws: RiskEvaluationError.self) { try RiskEvaluationInput(measurements: []) }
        #expect(throws: RiskEvaluationError.self) { try RiskEvaluationInput(measurements: [newer, newer]) }
    }

    @Test func unconfiguredEvaluatorCannotProduceClinicalOutput() async throws {
        let evaluator: any RiskEvaluating = UnconfiguredRiskEvaluator()
        let input = try RiskEvaluationInput(measurements: [sample("example", value: 1)])
        do {
            _ = try await evaluator.evaluate(input: input)
            Issue.record("Unconfigured evaluation must not return an assessment")
        } catch RiskEvaluationError.notConfigured { }
    }

    @Test func unconfiguredGuidanceCannotProduceRecommendations() async throws {
        let provider: any HealthGuidanceProviding = UnconfiguredHealthGuidanceProvider()
        let context = HealthGuidanceContext(assessmentId: "reference-only")
        do {
            _ = try await provider.sendMessage(message: "Test input", context: context)
            Issue.record("Unconfigured guidance must not return a response")
        } catch HealthGuidanceError.notConfigured { }
        let object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(context)) as? [String: Any])
        #expect(Set(object.keys) == ["assessmentId"])
    }

    @Test func unavailableAssessmentCannotCarryInventedResults() throws {
        let unavailable = try assessment(validity: .unavailable)
        #expect(unavailable.riskScore == nil && unavailable.riskLevel == nil && unavailable.confidence == nil)
        #expect(try JSONDecoder().decode(RiskAssessment.self, from: JSONEncoder().encode(unavailable)) == unavailable)
        for validity in [AssessmentValidity.unavailable, .needsReview] {
            #expect(throws: RiskEvaluationError.self) {
                try assessment(validity: validity, score: AssessmentValue(value: 1, scaleIdentifier: "test-only"))
            }
        }
    }

    @Test func assessmentHasNoAssumedProbabilityScaleOrClinicalCategory() throws {
        // Fixture only; neither configured UI nor any evaluator constructs this object.
        let fixture = try assessment(validity: .validated,
                                     score: AssessmentValue(value: -1e12, scaleIdentifier: "arbitrary-test-scale"))
        #expect(fixture.measurementIds == ["one", "two"] && fixture.riskLevel == nil)
        #expect(try JSONDecoder().decode(RiskAssessment.self, from: JSONEncoder().encode(fixture)) == fixture)
        for value in [Double.nan, .infinity, -.infinity] {
            #expect(throws: RiskEvaluationError.self) {
                try assessment(validity: .validated, score: AssessmentValue(value: value, scaleIdentifier: "test-only"))
            }
        }
    }

    @Test func decodingCannotBypassUnavailableResultInvariant() throws {
        let valid = try assessment(validity: .validated, score: AssessmentValue(value: 2, scaleIdentifier: "test-only"))
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(valid)) as? [String: Any])
        object["validity"] = "unavailable"
        let data = try JSONSerialization.data(withJSONObject: object)
        #expect(throws: RiskEvaluationError.self) { try JSONDecoder().decode(RiskAssessment.self, from: data) }
    }

    private func assessment(validity: AssessmentValidity, score: AssessmentValue? = nil) throws -> RiskAssessment {
        try RiskAssessment(assessmentId: "fixture", measurementIds: ["one", "two"], modelVersion: "test-only",
                           createdAt: Date(timeIntervalSince1970: 1000), validity: validity, riskScore: score)
    }
    private func sample(_ id: String, value: Double) -> WatchThePressure.Measurement {
        WatchThePressure.Measurement(measurementId: id, deviceId: "development-simulator",
            timestamp: Date(timeIntervalSince1970: 1000), source: .simulated, signalQuality: .unknown,
            metrics: ["researchDefined": MetricValue(value: value, unit: "test-only")],
            schemaVersion: 1, createdAt: Date(timeIntervalSince1970: 1000))
    }
}
