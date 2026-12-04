import SwiftUI

struct AccountHomeView: View {
    @Environment(\.scenePhase) private var scenePhase
    let user: AuthUser
    let profile: UserProfile
    let logout: () -> Void
    @State private var selectedTab = AccountTab.home
    @State private var recording = ExampleRecording()
    @StateObject private var savedHistory: DashboardViewModel
    private enum AccountTab: Hashable { case home, history, clinics, forecast, profile }
    private struct Playback: Equatable { let phase: ExampleRecording.Phase; let scene: ScenePhase }

    init(user: AuthUser, profile: UserProfile, measurements: any MeasurementServicing,
         devices: any DeviceServicing, logout: @escaping () -> Void) {
        self.user = user
        self.profile = profile
        self.logout = logout
        _savedHistory = StateObject(wrappedValue: DashboardViewModel(uid: user.id, service: measurements,
            devices: devices, source: SimulatedMeasurementSource()))
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "heart", value: .home) {
                NavigationStack { RecordingView(profile: profile, recording: recording) }
            }
            Tab("History", systemImage: "clock", value: .history) {
                NavigationStack {
                    List {
                        Section {
                            if recording.readings.isEmpty {
                                Text("Start a recording to see readings from this session.")
                                    .foregroundStyle(AppTheme.secondary)
                            }
                            ForEach(recording.readings.reversed()) { reading in
                                RecordingReadingView(reading: reading)
                            }
                        } header: {
                            Text("Blood Pressure Readings")
                        } footer: {
                            if !recording.readings.isEmpty {
                                Text("Prerecorded samples")
                            }
                        }
                        Section {
                            NavigationLink("Previously saved readings") {
                                MeasurementHistoryView(model: savedHistory)
                                    .onAppear { if scenePhase == .active { savedHistory.start() } }
                                    .onDisappear { savedHistory.stop() }
                                    .onChange(of: scenePhase) { _, phase in
                                        if phase == .background { savedHistory.suspend() }
                                        else if phase == .active { savedHistory.start() }
                                    }
                            }
                        }
                    }.navigationTitle("History")
                }
            }
            Tab("Clinics", systemImage: "map", value: .clinics) {
                NavigationStack { NearbyClinicsView() }
            }
            Tab("Forecast", systemImage: "chart.line.uptrend.xyaxis", value: .forecast) {
                NavigationStack { BPForecastView(uid: user.id, recording: recording) }
            }
            Tab("Profile", systemImage: "person.crop.circle", value: .profile) {
                NavigationStack { ProfileView(user: user, profile: profile, logout: { recording.stop(); logout() }) }
            }
        }
        .task(id: recording.runID) {
            let id = recording.runID
            do {
                if let alert = try recording.nextAlert() {
                    try await RecordingNotifications.schedule(id: id, category: alert.category, due: alert.due)
                }
            } catch {
                // The recording still presents the in-app alert if notification scheduling fails.
            }
        }
        .task(id: Playback(phase: recording.phase, scene: scenePhase)) {
            while recording.phase == .running, scenePhase == .active,
                  !Task.isCancelled, let deadline = recording.nextDue {
                let delay = deadline.timeIntervalSinceNow
                if delay > 0 {
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                }
                guard scenePhase == .active, !Task.isCancelled else { return }
                recording.advance(now: deadline)
            }
        }
        .onDisappear { recording.stop() }
        .alert("Example reading", isPresented: Binding(
            get: { recording.notice != nil },
            set: { if !$0 { recording.acknowledge() } }
        ), presenting: recording.notice) { category in
            Button(category == .high ? "View Nearby Clinics" : "OK") {
                recording.acknowledge()
                if category == .high { selectedTab = .clinics }
            }
        } message: { category in
            Text("The example was classified as \(category.exampleLabel.lowercased()). It was not measured from you.\(category == .high ? " You can explore the clinic finder next." : "")")
        }
    }
}
