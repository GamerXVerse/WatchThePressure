import Foundation

nonisolated struct BPForecast: Decodable, Sendable {
    struct Tree: Decodable {
        let left: [Int]
        let right: [Int]
        let features: [Int]
        let values: [Float]
        let missingLeft: [Bool]

        func evaluate(_ input: [Float?]) throws -> Float {
            let count = values.count
            guard left.count == count, right.count == count, features.count == count,
                  missingLeft.count == count else { throw Error.invalid }
            var i = 0
            for _ in 0..<count {
                guard values.indices.contains(i), values[i].isFinite else { throw Error.invalid }
                if left[i] == -1, right[i] == -1 { return values[i] }
                guard left[i] >= 0, right[i] >= 0, input.indices.contains(features[i]) else {
                    throw Error.invalid
                }
                let goesLeft = input[features[i]].map { $0 < values[i] } ?? missingLeft[i]
                i = goesLeft ? left[i] : right[i]
            }
            throw Error.invalid
        }
    }

    struct Regressor: Decodable {
        let base: Float
        let trees: [Tree]
    }

    struct Example: Decodable {
        let features: [Float?]
        let actual: [Float]
        let referencePrediction: [Float]
    }

    struct Evaluation: Decodable {
        let windows: Int
        let mae_mmHg: [String: [Double]]
    }

    struct Input: Equatable {
        struct Reading: Equatable {
            let timestamp: Date
            let systolic: Double
            let diastolic: Double

            init?(_ measurement: Measurement) {
                guard let systolic = measurement.metrics["systolic"], systolic.unit == "mmHg",
                      let diastolic = measurement.metrics["diastolic"], diastolic.unit == "mmHg",
                      systolic.value.isFinite, diastolic.value.isFinite,
                      systolic.value > diastolic.value, diastolic.value > 0,
                      measurement.timestamp.timeIntervalSinceReferenceDate.isFinite else { return nil }
                timestamp = measurement.timestamp
                self.systolic = systolic.value
                self.diastolic = diastolic.value
            }
        }

        let latest: Reading
        let observedDays: Int
        let features: [Float?]

        init?(measurements: [Measurement], calendar: Calendar = Calendar(identifier: .gregorian)) {
            let readings = measurements.compactMap(Reading.init)
            guard let latest = readings.max(by: { $0.timestamp < $1.timestamp }) else { return nil }
            self.latest = latest
            let origin = calendar.startOfDay(for: latest.timestamp)
            let byDay = Dictionary(grouping: readings) { calendar.startOfDay(for: $0.timestamp) }
            let dailyMedians = (0...7).map { lag -> [Double]? in
                guard let day = calendar.date(byAdding: .day, value: -lag, to: origin),
                      let readings = byDay[day] else { return nil }
                return [Self.median(readings.map(\.systolic)), Self.median(readings.map(\.diastolic))]
            }

            // Match the training order. Day -7 is a lag but is outside the trailing seven-day mean.
            let trailing = dailyMedians.prefix(7).compactMap { $0 }
            guard !trailing.isEmpty else { return nil }
            observedDays = trailing.count
            let lags: [Float?] = [0, 1, 2, 3, 7].flatMap { lag -> [Float?] in
                guard let pair = dailyMedians[lag] else { return [nil, nil] }
                return pair.map { Float($0) }
            }
            let averages = (0..<2).map { channel in
                Float(trailing.reduce(0.0) { $0 + $1[channel] } / Double(trailing.count))
            }
            features = lags + averages.map(Optional.some) + [Float(trailing.count)]
        }

        private static func median(_ values: [Double]) -> Double {
            let ordered = values.sorted()
            let middle = ordered.count / 2
            if ordered.count.isMultiple(of: 2) {
                return (ordered[middle - 1] + ordered[middle]) / 2
            }
            return ordered[middle]
        }
    }

    enum Error: Swift.Error { case invalid }
    let version: Int
    let horizonDays: Int
    let featureCount: Int
    let examples: [Example]
    let models: [Regressor]
    let evaluation: Evaluation

    static func load() throws -> Self {
        guard let url = Bundle.main.url(forResource: "BPForecastModel", withExtension: "json") else {
            throw Error.invalid
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }

    func predict(_ input: Input) throws -> [Int] {
        try rawPrediction(features: input.features).map { value in
            let rounded = (value / 2).rounded(.toNearestOrAwayFromZero) * 2
            guard let reading = Int(exactly: rounded) else { throw Error.invalid }
            return reading
        }
    }

    func rawPrediction(features: [Float?]) throws -> [Float] {
        guard version == 2, horizonDays == 5, featureCount == 13, models.count == 2,
              features.count == featureCount,
              features.compactMap({ $0 }).allSatisfy(\.isFinite) else { throw Error.invalid }
        return try models.map { model in
            guard !model.trees.isEmpty else { throw Error.invalid }
            let value = try model.trees.reduce(model.base) { total, tree in
                total + (try tree.evaluate(features))
            }
            guard value.isFinite else { throw Error.invalid }
            return value
        }
    }
}
