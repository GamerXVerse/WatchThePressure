import Combine
import Foundation

@MainActor
final class DashboardViewModel: ObservableObject {
    @Published private(set) var feed: MeasurementFeed?
    @Published private(set) var isLoading = false
    @Published private(set) var loadError: String?
    @Published private(set) var saveError: String?
    @Published private(set) var deviceError: String?
    @Published private(set) var devices: [Device] = []
    @Published private(set) var isSaving = false
    @Published private(set) var pendingMeasurement: Measurement?
    @Published private(set) var saveStatus: String?

    let history: MeasurementHistoryViewModel
    @Published private(set) var isDeviceLoading = false

    var measurements: [Measurement] { feed?.measurements ?? [] }
    var latestMeasurement: Measurement? { measurements.first }
    private let uid: String
    private let service: any MeasurementServicing
    private let deviceService: any DeviceServicing
    private let source: any OnDemandMeasurementSource
    private var observation: MeasurementObservation?
    private var observationTask: Task<Void, Never>?
    private var deviceTask: Task<Void, Never>?
    private var sourceStream: AsyncThrowingStream<Measurement, Error>?
    private var activeID: UUID?

    init(uid: String, service: any MeasurementServicing, devices: any DeviceServicing,
         source: any OnDemandMeasurementSource) {
        self.history = MeasurementHistoryViewModel(uid: uid, service: service)
        self.uid = uid
        self.service = service
        self.deviceService = devices
        self.source = source
    }
    deinit { observationTask?.cancel(); deviceTask?.cancel() }

    func start() {
        guard activeID == nil else { return }
        let token = UUID()
        activeID = token
        isLoading = true
        loadError = nil
        do {
            let observation = try service.observeMeasurements()
            self.observation = observation
            let updates = observation.updates
            observationTask = Task { [weak self] in
                do {
                    for try await feed in updates {
                        guard !Task.isCancelled, self?.activeID == token else { return }
                        guard self?.uid == feed.ownerUID else { throw DataServiceError.sessionChanged }
                        self?.feed = feed
                        self?.isLoading = false
                    }
                } catch {
                    if !Task.isCancelled, self?.activeID == token {
                        self?.loadError = DataErrorMessage.message(for: error)
                        self?.isLoading = false
                    }
                }
                if self?.activeID == token { self?.observation?.cancel() }
            }
        } catch {
            loadError = DataErrorMessage.message(for: error)
            isLoading = false
        }
        isDeviceLoading = true
        let deviceService = deviceService
        deviceTask = Task { [weak self] in
            defer { if self?.activeID == token { self?.isDeviceLoading = false } }
            do {
                let records = try await deviceService.fetchDevices()
                guard !Task.isCancelled, self?.activeID == token else { return }
                self?.devices = records
                self?.deviceError = nil
            } catch {
                if !Task.isCancelled, self?.activeID == token { self?.deviceError = DataErrorMessage.message(for: error) }
            }
        }
    }

    func retryObservation() {
        guard !isSaving else { return }
        stopObservation()
        activeID = nil
        start()
    }

    func stop() {
        activeID = nil
        stopObservation()
        source.stop()
        sourceStream = nil
        history.reset()
        saveStatus = nil
        saveError = nil
        loadError = nil
        deviceError = nil
        isDeviceLoading = false
        feed = nil
        devices = []
        pendingMeasurement = nil
        isSaving = false
        isLoading = false
    }

    /// Keep committed presentation and the exact retry sample, but detach in background.
    func suspend() {
        activeID = nil
        stopObservation()
        history.reset()
        source.stop()
        sourceStream = nil
        isSaving = false
        isLoading = false
        isDeviceLoading = false
    }

    func generateAndSave() async {
        guard !isSaving, activeID != nil else { return }
        let token = activeID
        isSaving = true
        saveError = nil
        saveStatus = nil
        defer { if activeID == token { isSaving = false } }
        do {
            if pendingMeasurement == nil {
                if !source.isRunning { sourceStream = try await source.start() }
                guard activeID == token, !Task.isCancelled else { return }
                // Direct capture avoids losing samples in the simulator's newest-only preview stream.
                let generated = try source.generateMeasurement()
                try MeasurementValidation.validate(generated)
                pendingMeasurement = generated
            }
            guard let measurement = pendingMeasurement else { return }
            let registered = try await ensureDevice(for: measurement)
            guard activeID == token, !Task.isCancelled else { return }
            _ = try await service.saveMeasurement(measurement)
            guard activeID == token, !Task.isCancelled else { return }
            deviceTask?.cancel()
            deviceTask = nil
            deviceError = nil
            isDeviceLoading = false
            devices.removeAll { $0.id == registered.id }
            devices.append(registered)
            pendingMeasurement = nil
            saveStatus = "Saved to Firestore. Dashboard and history update from the live feed."
            // Deliberately do not insert into the UI here; the shared observer is authoritative.
        } catch {
            if activeID == token, !Task.isCancelled { saveError = DataErrorMessage.message(for: error) }
        }
    }

    private func ensureDevice(for measurement: Measurement) async throws -> Device {
        guard measurement.source == .simulated else {
            throw DataServiceError.invalidInput("This development control requires a simulated sample.")
        }
        if let existing = try await deviceService.fetchDevice(id: measurement.deviceId) {
            guard existing.source == .simulated else {
                throw DataServiceError.invalidInput("The simulator ID belongs to a physical device record.")
            }
            return existing
        }
        return try await deviceService.saveDevice(DeviceInput(deviceId: measurement.deviceId, status: .registered,
                                                            firmwareVersion: nil, lastSeen: nil, source: .simulated))
    }
    private func stopObservation() {
        observationTask?.cancel()
        deviceTask?.cancel()
        observationTask = nil
        deviceTask = nil
        observation?.cancel()
        observation = nil
    }
}
