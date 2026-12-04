import SwiftUI

struct RecordingView: View {
    let profile: UserProfile
    let recording: ExampleRecording
    @State private var notificationStatus: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 16) {
                    BrandMark()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("WatchThePressure").font(.title2.weight(.semibold))
                        Text("Welcome, \(profile.firstName)").foregroundStyle(AppTheme.secondary)
                    }
                }
                SectionHeading(title: "Blood Pressure Readings")
                if let latest = recording.readings.last {
                    RecordingReadingView(reading: latest)
                } else {
                    AppEmptyState(title: "Ready to record", symbol: "waveform",
                                  message: "Start a session to see readings arrive over time.")
                }
                if let error = recording.error {
                    AppErrorView(title: "Recording unavailable", message: error)
                }
                switch recording.phase {
                case .idle: primary("Start Recording", icon: "record.circle", action: recording.start)
                case .running:
                    ProgressView("Playing readings…")
                    Button("Stop Recording", action: recording.stop).buttonStyle(.bordered)
                case .paused:
                    primary("Resume Recording", icon: "play.circle", action: recording.resume)
                    Button("Stop Recording", action: recording.stop).buttonStyle(.bordered)
                case .finished:
                    Text("Recording complete").font(.subheadline).foregroundStyle(AppTheme.secondary)
                    primary("Start Recording", icon: "record.circle", action: recording.start)
                }
                Text("Make sure device is online and situated on wrist properly")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.secondary)
                Divider()
                Button("Enable recording notification sounds", systemImage: "bell") {
                    Task {
                        do {
                            let enabled = try await RecordingNotifications.requestPermission()
                            notificationStatus = enabled
                                ? "Notifications enabled. Sound follows iOS settings."
                                : "Notifications are off. You can enable them in Settings."
                        } catch {
                            notificationStatus = "Couldn't enable notifications. Check iOS Settings."
                        }
                    }
                }.disabled(recording.phase == .running)
                if let notificationStatus { Text(notificationStatus).font(.footnote) }
            }
            .padding(AppTheme.pagePadding).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }
        .background(AppTheme.canvas)
        .navigationTitle("Blood Pressure")
    }

    private func primary(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).fontWeight(.semibold).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent).controlSize(.large).tint(AppTheme.action)
        .accessibilityIdentifier("recording.primary")
    }
}

struct RecordingReadingView: View {
    let reading: ExampleReading

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(reading.measurement.timestamp, format: .dateTime.hour().minute().second())
                .font(.subheadline).foregroundStyle(AppTheme.secondary)
            LabeledContent("Category", value: reading.category.exampleLabel)
                .font(.headline).accessibilityIdentifier("recording.category")
            ForEach(["systolic", "diastolic", "heartRate"], id: \.self) { key in
                if let metric = reading.measurement.metrics[key] {
                    LabeledContent(MetricPresentation.name(key),
                                   value: "\(MetricPresentation.value(metric)) \(metric.unit)")
                        .monospacedDigit()
                }
            }
        }.padding(.vertical, 8)
    }
}
