import Foundation

nonisolated enum BPResearchCategory: String, CaseIterable, Sendable {
    case neither, high, low
}

nonisolated enum BPResearchError: Error, Equatable {
    case unsupportedSource, invalidMeasurement, modelUnavailable
}

/// Isolated from RiskEvaluating: this reproduces dataset labels, not clinical assessments.
nonisolated struct BPResearchClassifier: Decodable, Sendable {
    private struct Tree: Decodable, Sendable {
        let classIndex: Int
        let left: [Int]
        let right: [Int]
        let features: [Int]
        let values: [Float]
        let missingLeft: [Int]

        func leaf(for input: [Float?]) throws -> Float {
            let count = values.count
            guard count > 0, left.count == count, right.count == count,
                  features.count == count, missingLeft.count == count else {
                throw BPResearchError.modelUnavailable
            }
            var index = 0
            // Bound traversal even if a replacement resource is malformed.
            for _ in 0..<count {
                guard values.indices.contains(index), values[index].isFinite else {
                    throw BPResearchError.modelUnavailable
                }
                if left[index] == -1, right[index] == -1 { return values[index] }
                guard left[index] >= 0, right[index] >= 0, input.indices.contains(features[index]),
                      (0...1).contains(missingLeft[index]) else { throw BPResearchError.modelUnavailable }
                let goLeft = input[features[index]].map { $0 < values[index] } ?? (missingLeft[index] == 1)
                index = goLeft ? left[index] : right[index]
            }
            throw BPResearchError.modelUnavailable
        }
    }

    private let formatVersion: Int
    private let features: [String]
    private let classes: [String]
    private let baseMargins: [Float]
    private let trees: [Tree]

    private static let bundled: Result<Self, BPResearchError> = Result<Self, any Error> {
        guard let url = Bundle.main.url(forResource: "BPResearchModel", withExtension: "json") else {
            throw BPResearchError.modelUnavailable
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }.mapError { _ in BPResearchError.modelUnavailable }

    static func loadBundled() throws -> Self { try bundled.get() }

    // Fixed, disclosed adult fixture; the preview does not use profile information.
    static let exampleAge = 45

    func classify(_ measurement: Measurement) throws -> BPResearchCategory {
        guard measurement.source == .simulated else { throw BPResearchError.unsupportedSource }
        func value(_ key: String, unit: String) throws -> Float? {
            guard let metric = measurement.metrics[key] else { return nil }
            let number = Float(metric.value)
            guard metric.unit == unit, number.isFinite, number > 0 else {
                throw BPResearchError.invalidMeasurement
            }
            return number
        }
        guard let systolic = try value("systolic", unit: "mmHg"),
              let diastolic = try value("diastolic", unit: "mmHg"), systolic > diastolic else {
            throw BPResearchError.invalidMeasurement
        }
        let pulse = try value("heartRate", unit: "bpm")
        let scores = try probabilities(for: [Float(Self.exampleAge), systolic, diastolic, pulse])
        // XGBoost resolves equal scores in favor of the first class.
        let best = scores.indices.reduce(0) { scores[$1] > scores[$0] ? $1 : $0 }
        return BPResearchCategory.allCases[best]
    }

    func probabilities(for input: [Float?]) throws -> [Double] {
        guard formatVersion == 1, features == ["age", "systolic", "diastolic", "pulse"],
              classes == BPResearchCategory.allCases.map(\.rawValue),
              baseMargins.count == classes.count, baseMargins.allSatisfy(\.isFinite),
              !trees.isEmpty, input.count == features.count else { throw BPResearchError.modelUnavailable }
        var margins = baseMargins
        for tree in trees {
            guard margins.indices.contains(tree.classIndex) else { throw BPResearchError.modelUnavailable }
            margins[tree.classIndex] += try tree.leaf(for: input)
        }
        guard margins.allSatisfy(\.isFinite), let maximum = margins.max() else {
            throw BPResearchError.modelUnavailable
        }
        let weights = margins.map { exp(Double($0 - maximum)) }
        let total = weights.reduce(0, +)
        return weights.map { $0 / total }
    }
}
