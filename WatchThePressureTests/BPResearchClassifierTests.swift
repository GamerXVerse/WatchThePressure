import Foundation
import Testing
@testable import WatchThePressure

struct BPResearchClassifierTests {
    private struct Reference: Decodable {
        let features: [Float?]
        let probabilities: [Double]
    }

    @Test func bundledModelMatchesPythonXGBoost() throws {
        let url = try #require(Bundle(for: FixtureBundle.self).url(
            forResource: "BPResearchParity", withExtension: "json"))
        let cases = try JSONDecoder().decode([Reference].self, from: Data(contentsOf: url))
        #expect(cases.count == 108)
        let model = try BPResearchClassifier.loadBundled()
        for sample in cases {
            let actual = try model.probabilities(for: sample.features)
            #expect(actual.count == sample.probabilities.count)
            for (swift, python) in zip(actual, sample.probabilities) {
                #expect(abs(swift - python) < 0.00001)
            }
        }
    }

    @Test func adapterUsesTrainedCategoriesAndAllowsMissingPulse() throws {
        let model = try BPResearchClassifier.loadBundled()
        #expect(try model.classify(sample(systolic: 118, diastolic: 75)) == .neither)
        #expect(try model.classify(sample(systolic: 145, diastolic: 88)) == .high)
        #expect(try model.classify(sample(systolic: 85, diastolic: 55)) == .low)
    }

    @Test func rejectsDeviceSourceAndInvalidPressure() throws {
        let model = try BPResearchClassifier.loadBundled()
        #expect(throws: BPResearchError.unsupportedSource) {
            try model.classify(sample(systolic: 145, diastolic: 88, source: .device))
        }
        for measurement in [sample(systolic: .nan, diastolic: 80),
                            sample(systolic: 80, diastolic: 85),
                            sample(systolic: 140, diastolic: 85, unit: "kPa")] {
            #expect(throws: BPResearchError.invalidMeasurement) { try model.classify(measurement) }
        }
    }

    private func sample(systolic: Double, diastolic: Double, unit: String = "mmHg",
                        source: MeasurementSourceType = .simulated) -> WatchThePressure.Measurement {
        let now = Date()
        return .init(measurementId: "research-fixture", deviceId: "test", timestamp: now, source: source,
                     signalQuality: .unknown, metrics: [
                        "systolic": .init(value: systolic, unit: unit),
                        "diastolic": .init(value: diastolic, unit: "mmHg")
                     ], schemaVersion: 1, createdAt: now)
    }

    private final class FixtureBundle {}
}
