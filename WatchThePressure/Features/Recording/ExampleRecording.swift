import Foundation
import Observation

nonisolated struct RecordingScript: Decodable, Sendable {
    struct Sample: Decodable, Sendable {
        let systolic: Double
        let diastolic: Double
        let pulse: Double?

        func measurement(at time: Date) -> Measurement {
            var metrics = ["systolic": MetricValue(value: systolic, unit: "mmHg"),
                           "diastolic": MetricValue(value: diastolic, unit: "mmHg")]
            if let pulse { metrics["heartRate"] = MetricValue(value: pulse, unit: "bpm") }
            return Measurement(measurementId: UUID().uuidString, deviceId: "example-recording",
                               timestamp: time, source: .simulated, signalQuality: nil,
                               metrics: metrics, schemaVersion: 1, createdAt: time)
        }
    }

    let version: Int
    let intervalSeconds: Int
    let samples: [Sample]

    static func loadBundled() throws -> Self {
        guard let url = Bundle.main.url(forResource: "BPRecordingSamples", withExtension: "json") else {
            throw BPResearchError.invalidMeasurement
        }
        let script = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard script.version == 1, (1...120).contains(script.intervalSeconds),
              (1...100).contains(script.samples.count) else { throw BPResearchError.invalidMeasurement }
        return script
    }
}

extension BPResearchCategory {
    var exampleLabel: String {
        switch self {
        case .neither: "Medium"
        case .high: "High"
        case .low: "Low"
        }
    }
}

struct ExampleReading: Identifiable {
    let measurement: Measurement
    let category: BPResearchCategory
    var id: String { measurement.id }
}

@Observable
final class ExampleRecording {
    enum Phase: Equatable { case idle, running, paused, finished }
    private(set) var phase: Phase = .idle
    private(set) var readings: [ExampleReading] = []
    private(set) var notice: BPResearchCategory?
    private(set) var error: String?
    private var script: RecordingScript?
    private var classifier: BPResearchClassifier?
    private(set) var runID = UUID()
    private(set) var nextDue: Date?
    var interval: Duration { .seconds(script?.intervalSeconds ?? 5) }

    func start() {
        guard phase != .running, notice == nil else { return }
        error = nil
        do {
            script = try RecordingScript.loadBundled()
            classifier = try BPResearchClassifier.loadBundled()
            readings.removeAll()
            begin(at: .now)
        } catch {
            phase = .idle
            self.error = "The example recording couldn't be loaded."
        }
    }

    func pause() {
        if phase == .running {
            RecordingNotifications.cancel(runID)
            phase = .paused
            nextDue = nil
        }
    }

    func resume() {
        if phase == .paused, notice == nil {
            begin(at: .now.addingTimeInterval(Double(script?.intervalSeconds ?? 5)))
        }
    }

    private func begin(at date: Date) {
        RecordingNotifications.cancel(runID)
        runID = UUID()
        nextDue = date
        phase = .running
    }

    // Only schedule the next abnormal example. Further samples wait for acknowledgment.
    func nextAlert() throws -> (category: BPResearchCategory, due: Date)? {
        guard phase == .running, let script, let classifier, let nextDue else { return nil }
        for (offset, sample) in script.samples.dropFirst(readings.count).enumerated() {
            let time = nextDue.addingTimeInterval(Double(offset * script.intervalSeconds))
            let category = try classifier.classify(sample.measurement(at: time))
            if category != .neither { return (category, time) }
        }
        return nil
    }
    func acknowledge() { notice = nil }
    func stop() {
        RecordingNotifications.cancel(runID)
        runID = UUID()
        nextDue = nil
        phase = readings.isEmpty ? .idle : .finished
        notice = nil
    }

    func advance(now: Date = .now) {
        guard phase == .running, let script, let classifier else { return }
        guard readings.count < script.samples.count else { stop(); return }
        let measurement = script.samples[readings.count].measurement(at: now)
        do {
            let category = try classifier.classify(measurement)
            readings.append(.init(measurement: measurement, category: category))
            if readings.count == script.samples.count { phase = .finished }
            else if category != .neither { phase = .paused }
            if category != .neither { notice = category }
            nextDue = phase == .running ? now.addingTimeInterval(Double(script.intervalSeconds)) : nil
        } catch {
            RecordingNotifications.cancel(runID)
            nextDue = nil
            phase = .finished
            self.error = "This example couldn't be classified."
        }
    }
}
