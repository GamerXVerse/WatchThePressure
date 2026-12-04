import SwiftUI

struct DashboardView: View {
    let profile: UserProfile
    @ObservedObject var model: DashboardViewModel
    var showHistory: () -> Void = {}
    var showDevice: () -> Void = {}
    @State private var detail: Measurement?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Welcome, \(profile.firstName)").font(.subheadline).foregroundStyle(AppTheme.secondary)
                    Button(action: showDevice) {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "desktopcomputer").foregroundStyle(AppTheme.accent)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(DevelopmentDevice.displayName).font(.subheadline.weight(.medium))
                                Text(deviceSummary).font(.footnote).foregroundStyle(AppTheme.secondary)
                            }
                            Spacer(); Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                        }.frame(minHeight: 44)
                    }.buttonStyle(.plain).accessibilityIdentifier("home.device")
                }
                MeasurementFeedStatusView(model: model)
                if let latest = model.latestMeasurement {
                    latestSection(latest)
                } else if model.isLoading {
                    MeasurementLoadingView()
                } else if let feed = model.feed, !feed.isFromCache, feed.invalidCount == 0, feed.pendingCount == 0, model.loadError == nil {
                    AppEmptyState(title: "Your first measurement awaits", symbol: "chart.xyaxis.line",
                                  message: "Generate a test measurement to explore your overview. All development values are simulated.")
                }
                generateControl
                if !model.measurements.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 20) {
                        SectionHeading(title: "Recent trend", detail: "Recorded values, without medical interpretation.")
                        MetricChartView(measurements: model.measurements)
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 16) {
                        (dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout())) {
                            SectionHeading(title: "Recent measurements")
                            Spacer()
                            Button("See All", action: showHistory).font(.subheadline).frame(minHeight: 44)
                        }
                        ForEach(Array(model.measurements.prefix(3))) { measurement in
                            Button { detail = measurement } label: {
                                HStack(alignment: .center) {
                                    MeasurementSummaryView(measurement: measurement)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            if measurement.id != model.measurements.prefix(3).last?.id { Divider() }
                        }
                    }
                }
                Divider()
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeading(title: "Risk analysis")
                    Text("Risk analysis pending research validation").font(.headline)
                    Text("We're determining which physiological metrics can support validated analysis. No risk score or medical conclusion is available.")
                        .font(.subheadline).foregroundStyle(AppTheme.secondary)
                    NavigationLink { GuidancePlaceholderView() } label: {
                        HStack { Label("Health Guidance", systemImage: "text.bubble"); Spacer(); Image(systemName: "chevron.right").font(.footnote) }
                            .frame(minHeight: 44)
                    }.accessibilityIdentifier("home.guidance")
                }
                Text("Development prototype · synthetic observations are not medical device readings.")
                    .font(.footnote).foregroundStyle(AppTheme.secondary)
            }
            .padding(AppTheme.pagePadding).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .background(AppTheme.canvas).navigationTitle("Health Overview")
        .sheet(item: $detail) { measurement in
            NavigationStack {
                MeasurementDetailView(measurement: measurement)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { SheetDoneButton() } }
            }.presentationDetents([.large]).presentationDragIndicator(.visible)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.latestMeasurement?.id)
        .sensoryFeedback(.success, trigger: model.saveStatus) { _, new in new != nil }
        .sensoryFeedback(.error, trigger: model.saveError) { _, new in new != nil }
    }
    private var deviceSummary: String {
        if model.isDeviceLoading { return "Loading device records…" }
        if model.deviceError != nil { return "Device records unavailable · tap to retry" }
        if let device = model.devices.first(where: { $0.id == DevelopmentDevice.id }) {
            return "\(device.status == .registered ? "Registered" : "Inactive") · no hardware connection"
        }
        return "Ready to simulate · no hardware connection"
    }
    private func latestSection(_ measurement: Measurement) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            (dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout())) {
                SectionHeading(title: "Latest measurement")
                Spacer()
                Button { detail = measurement } label: { Image(systemName: "arrow.up.right").frame(width: 44, height: 44) }
                    .buttonStyle(.glass).accessibilityLabel("View latest measurement details").accessibilityIdentifier("home.latestDetails")
            }
            Text(measurement.source == .simulated ? "Synthetic development sample" : "Unverified device-labeled data")
                .font(.footnote.weight(.medium)).foregroundStyle(AppTheme.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 280 : 150), alignment: .leading)], alignment: .leading, spacing: 24) {
                ForEach(Array(MetricPresentation.keys(measurement.metrics).prefix(3)), id: \.self) { key in
                    if let metric = measurement.metrics[key] { MetricValueView(name: key, metric: metric) }
                }
            }
            if measurement.metrics.count > 3 { Button("View all \(measurement.metrics.count) metrics") { detail = measurement }.frame(minHeight: 44) }
            VStack(alignment: .leading, spacing: 8) {
                Label {
                    Text(measurement.timestamp, format: .dateTime.month(.abbreviated).day().hour().minute())
                } icon: { Image(systemName: "clock") }
                .font(.subheadline).foregroundStyle(AppTheme.secondary)
                .accessibilityLabel("Recorded \(measurement.timestamp.formatted())")
                SignalQualityView(quality: measurement.signalQuality, simulated: measurement.source == .simulated)
            }
        }
    }
    private var generateControl: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                Task { await model.generateAndSave() }
            } label: {
                HStack(spacing: 12) {
                    if model.isSaving { ProgressView().tint(.white) } else { Image(systemName: "plus") }
                    Text(model.pendingMeasurement == nil ? "Generate Test Measurement" : "Retry saving test measurement")
                        .fontWeight(.semibold)
                }.frame(maxWidth: .infinity).padding(.vertical, 8)
            }.buttonStyle(.borderedProminent).tint(AppTheme.action).controlSize(.large)
                .disabled(model.isSaving).accessibilityIdentifier("measurement.generate")
            Text(model.isSaving ? "Saving your test measurement…" : "Generates one simulated observation and saves it to your account.")
                .font(.footnote).foregroundStyle(AppTheme.secondary)
            if let error = model.saveError { AppErrorView(title: "Measurement couldn't be saved", message: error) }
            if model.saveStatus != nil { Label("Test measurement saved", systemImage: "checkmark.circle").font(.footnote).foregroundStyle(AppTheme.secondary) }
        }
    }
}
