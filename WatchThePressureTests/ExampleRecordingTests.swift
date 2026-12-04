import Testing
@testable import WatchThePressure

@MainActor
struct ExampleRecordingTests {
    @Test func scriptedRunClassifiesAndPausesAtBothAlerts() {
        let recording = ExampleRecording()
        recording.start()
        #expect(recording.interval == .seconds(5))
        recording.advance()
        #expect(recording.readings.last?.category == .neither)
        #expect(recording.notice == nil)

        recording.advance()
        #expect(recording.notice == .high)
        #expect(recording.phase == .paused)
        recording.resume()
        recording.advance()
        #expect(recording.readings.count == 2)

        recording.acknowledge()
        recording.resume()
        recording.advance()
        recording.advance()
        #expect(recording.notice == .low)
        #expect(recording.phase == .paused)

        recording.acknowledge()
        recording.resume()
        recording.advance()
        #expect(recording.phase == .finished)
        #expect(recording.readings.map(\.category) == [.neither, .high, .neither, .low, .neither])
        #expect(recording.readings.allSatisfy { $0.measurement.source == .simulated })
        for reading in recording.readings {
            let metrics = reading.measurement.metrics
            #expect(metrics["systolic"]?.value.truncatingRemainder(dividingBy: 2) == 0)
            #expect(metrics["diastolic"]?.value.truncatingRemainder(dividingBy: 2) == 0)
        }
        recording.advance()
        #expect(recording.readings.count == 5)
    }

    @Test func nextBackgroundAlertTracksTheCurrentRun() throws {
        let recording = ExampleRecording()
        recording.start()
        let first = try #require(recording.nextDue)
        let high = try #require(try recording.nextAlert())
        #expect(high.category == .high)
        #expect(high.due == first.addingTimeInterval(5))
        recording.advance(now: first)
        #expect(try recording.nextAlert()?.due == high.due)
        recording.advance(now: high.due)
        #expect(try recording.nextAlert() == nil)
        recording.acknowledge()
        recording.resume()
        let resumed = try #require(recording.nextDue)
        let low = try #require(try recording.nextAlert())
        #expect(low.category == .low)
        #expect(low.due == resumed.addingTimeInterval(5))
        recording.stop()
        #expect(try recording.nextAlert() == nil)
    }

    @Test func pauseStopAndRestartDoNotLeakReadingsBetweenSessions() {
        let recording = ExampleRecording()
        recording.start()
        recording.advance()
        recording.pause()
        recording.advance()
        #expect(recording.readings.count == 1)
        recording.stop()
        #expect(recording.phase == .finished)
        #expect(recording.notice == nil)
        recording.start()
        #expect(recording.readings.isEmpty)
        #expect(recording.phase == .running)
        recording.advance()
        #expect(recording.readings.first?.category == .neither)
    }
}
