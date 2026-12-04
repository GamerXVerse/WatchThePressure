import Combine
import Foundation

@MainActor
final class DevelopmentMeasurementViewModel: ObservableObject {
    enum State: Equatable { case stopped, starting, running }

    let device: Device
    @Published private(set) var state: State = .stopped
    @Published private(set) var latestMeasurement: Measurement?
    @Published private(set) var errorMessage: String?

    private let source: any OnDemandMeasurementSource
    private var consumptionTask: Task<Void, Never>?
    private var runID: UUID?

    init(device: Device, source: any OnDemandMeasurementSource) {
        self.device = device
        self.source = source
    }

    deinit { consumptionTask?.cancel() }

    func start() {
        guard state == .stopped else { return }
        guard device.source == .simulated, device.deviceId == source.deviceId else {
            errorMessage = "The development source must match a simulated device."
            return
        }
        errorMessage = nil
        state = .starting
        let token = UUID()
        runID = token
        let source = source
        consumptionTask = Task { [weak self] in
            do {
                guard !Task.isCancelled, self?.runID == token else { return }
                let stream = try await source.start()
                guard !Task.isCancelled, self?.runID == token else {
                    if self?.runID == nil { source.stop() }
                    return
                }
                self?.state = .running
                for try await measurement in stream {
                    guard !Task.isCancelled, self?.runID == token else { break }
                    // This developer tool cannot display physical-device data as simulated.
                    guard measurement.source == .simulated, measurement.deviceId == source.deviceId else {
                        throw MeasurementSourceError.invalidMeasurement
                    }
                    self?.latestMeasurement = measurement
                }
            } catch {
                if !Task.isCancelled, self?.runID == token {
                    self?.errorMessage = (error as? MeasurementSourceError)?.localizedDescription
                        ?? "The development source stopped unexpectedly. Please restart it."
                }
            }
            guard self?.runID == token else { return }
            source.stop()
            self?.runID = nil
            self?.state = .stopped
            self?.consumptionTask = nil
        }
    }

    func stop() {
        runID = nil
        consumptionTask?.cancel()
        consumptionTask = nil
        source.stop()
        state = .stopped
        latestMeasurement = nil
    }

    func generateTestMeasurement() {
        guard state == .running else {
            errorMessage = MeasurementSourceError.notRunning.localizedDescription
            return
        }
        errorMessage = nil
        do {
            // The preview is updated from the standardized stream, not a second data path.
            try source.generateMeasurement()
        } catch {
            errorMessage = (error as? MeasurementSourceError)?.localizedDescription
                ?? "Could not generate the synthetic sample. Please try again."
        }
    }
}
