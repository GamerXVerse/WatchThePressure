import Foundation
import Testing
@testable import WatchThePressure

struct BPForecastTests {
    @Test func shippedFiveDayForecastMatchesPythonOnHeldOutReferences() throws {
        let model = try BPForecast.load()
        #expect(model.horizonDays == 5)
        #expect(model.examples.count == 3)
        #expect(model.evaluation.windows == 21)
        #expect(model.examples.contains { $0.features.contains { $0 == nil } })
        for example in model.examples {
            let values = try model.rawPrediction(features: example.features)
            #expect(values.count == 2)
            #expect(values.count == example.referencePrediction.count)
            for (value, reference) in zip(values, example.referencePrediction) {
                #expect(abs(value - reference) < 0.001)
            }
        }
    }

    @Test @MainActor func forecastsChangeWithPlaybackAndRoundToEvenAfterInference() throws {
        let model = try BPForecast.load()
        let recording = ExampleRecording()
        let start = Date(timeIntervalSince1970: 1_750_003_200)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        #expect(BPForecast.Input(measurements: recording.readings.map(\.measurement), calendar: calendar) == nil)

        recording.start()
        recording.advance(now: start)
        let first = try #require(BPForecast.Input(measurements: recording.readings.map(\.measurement), calendar: calendar))
        #expect(first.latest.systolic == 118)
        #expect(first.latest.diastolic == 76)
        #expect(first.observedDays == 1)
        #expect(try model.predict(first) == [134, 82])

        recording.advance(now: start.addingTimeInterval(5))
        let next = try #require(BPForecast.Input(measurements: recording.readings.map(\.measurement), calendar: calendar))
        #expect(next.latest.systolic == 148)
        #expect(next.latest.diastolic == 92)
        #expect(try model.predict(next) == [134, 84])
    }

    @Test func featuresUseCalendarLagsAndDailyMedians() throws {
        let latest = Date(timeIntervalSince1970: 1_750_003_200)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let measurements = [
            RecordingScript.Sample(systolic: 146, diastolic: 90, pulse: nil)
                .measurement(at: latest.addingTimeInterval(-7 * 86_400)),
            RecordingScript.Sample(systolic: 124, diastolic: 76, pulse: nil).measurement(at: latest),
            RecordingScript.Sample(systolic: 132, diastolic: 84, pulse: nil)
                .measurement(at: latest.addingTimeInterval(-2 * 86_400)),
            RecordingScript.Sample(systolic: 118, diastolic: 72, pulse: nil)
                .measurement(at: latest.addingTimeInterval(-5)),
            RecordingScript.Sample(systolic: 119, diastolic: 70, pulse: nil)
                .measurement(at: latest.addingTimeInterval(-6 * 86_400))
        ]
        let input = try #require(BPForecast.Input(measurements: measurements, calendar: calendar))
        #expect(input.latest.timestamp == latest)
        #expect(input.latest.systolic == 124)
        #expect(input.observedDays == 3)
        #expect(input.features == [121, 74, nil, nil, 132, 84, nil, nil, 146, 90, 124, 76, 3])
    }
}
