import SwiftUI

/// Compact history row; complete metrics and storage metadata live in detail.
struct MeasurementSummaryView: View {
    let measurement: Measurement
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(measurement.timestamp, format: .dateTime.hour().minute()).font(.headline)
                Spacer()
                Text(measurement.timestamp, format: .dateTime.month(.abbreviated).day()).font(.subheadline).foregroundStyle(AppTheme.secondary)
            }
            Text(measurement.source == .simulated ? "Synthetic development sample" : "Device-labeled observation (unverified)")
                .font(.footnote).foregroundStyle(AppTheme.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 20) { compactMetrics }
                VStack(alignment: .leading, spacing: 8) { compactMetrics }
            }
            if measurement.metrics.count > 3 { Text("\(measurement.metrics.count - 3) more metrics in details").font(.footnote).foregroundStyle(AppTheme.secondary) }
            SignalQualityView(quality: measurement.signalQuality, simulated: measurement.source == .simulated)
        }
        .padding(.vertical, 10).accessibilityElement(children: .combine)
    }
    @ViewBuilder private var compactMetrics: some View {
        ForEach(Array(MetricPresentation.keys(measurement.metrics).prefix(3)), id: \.self) { key in
            if let metric = measurement.metrics[key] {
                VStack(alignment: .leading, spacing: 4) {
                    Text(MetricPresentation.name(key)).font(.caption).foregroundStyle(AppTheme.secondary)
                    Text("\(MetricPresentation.value(metric)) \(metric.unit)").font(.body.weight(.medium)).monospacedDigit()
                }
            }
        }
    }
}

struct MeasurementDetailView: View {
    let measurement: Measurement
    @State private var showsQuality = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(measurement.timestamp, format: .dateTime.weekday(.wide).month(.wide).day().year()).font(.headline)
                    Text(measurement.timestamp, format: .dateTime.hour().minute().second()).font(.subheadline).foregroundStyle(AppTheme.secondary)
                    Label(measurement.source == .simulated ? "Synthetic development sample" : "Unverified device-labeled data", systemImage: "info.circle")
                        .font(.subheadline).foregroundStyle(AppTheme.secondary)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 280 : 150), alignment: .leading)], alignment: .leading, spacing: 24) {
                    ForEach(MetricPresentation.keys(measurement.metrics), id: \.self) { key in
                        if let metric = measurement.metrics[key] { MetricValueView(name: key, metric: metric) }
                    }
                }
                Divider()
                Button { showsQuality = true } label: {
                    HStack { SignalQualityView(quality: measurement.signalQuality, simulated: measurement.source == .simulated); Spacer(); Image(systemName: "info.circle") }
                        .frame(minHeight: 44)
                }.buttonStyle(.plain).accessibilityHint("Explains reported signal quality")
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeading(title: "Observation details")
                    LabeledContent("Source", value: measurement.source == .simulated ? "Simulated" : "Device label · unverified")
                    LabeledContent("Device", value: measurement.deviceId)
                    DisclosureGroup("Storage details") {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Measurement ID").font(.subheadline.weight(.medium))
                            Text(measurement.id).font(.footnote).textSelection(.enabled)
                            LabeledContent("Saved", value: measurement.createdAt.formatted())
                        }.padding(.top, 12)
                    }
                }.font(.subheadline)
                Divider()
                if measurement.source == .simulated {
                    BPResearchPreview(measurement: measurement)
                    Divider()
                }
                SectionHeading(title: "Context, without conclusions", detail: "No validated risk model is configured. These values do not provide a diagnosis.")
                NavigationLink { GuidancePlaceholderView() } label: { Label("Health Guidance", systemImage: "text.bubble") }.frame(minHeight: 44)
            }.padding(AppTheme.pagePadding).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }
        .background(AppTheme.canvas).navigationTitle("Measurement").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsQuality) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        SectionHeading(title: "About signal quality")
                        SignalQualityView(quality: measurement.signalQuality, simulated: measurement.source == .simulated)
                        Text(measurement.source == .simulated
                             ? "This observation was generated by software. There is no sensor signal to assess, so signal quality is unknown."
                             : "This is the quality label supplied with the observation. The app does not calculate signal quality or infer medical accuracy from it.")
                            .foregroundStyle(AppTheme.secondary)
                    }.padding(24)
                }.navigationTitle("Signal quality").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { SheetDoneButton() } }
            }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
    }
}

struct MeasurementFeedStatusView: View {
    @ObservedObject var model: DashboardViewModel
    var body: some View {
        if let error = model.loadError {
            AppErrorView(title: "Measurements couldn't be loaded", message: error, retry: { model.retryObservation() })
                .disabled(model.isSaving)
        }
        if let feed = model.feed {
            if feed.isFromCache {
                Label("Saved on this device · waiting for a connection", systemImage: "wifi.slash")
                    .font(.footnote).foregroundStyle(AppTheme.secondary)
                if feed.measurements.isEmpty { Text("Connect to check for saved measurements.").font(.footnote).foregroundStyle(AppTheme.secondary) }
            }
            if feed.invalidCount > 0 {
                Label("\(feed.invalidCount) records couldn't be displayed.", systemImage: "exclamationmark.triangle")
                    .font(.footnote).foregroundStyle(AppTheme.secondary)
            }
            if feed.pendingCount > 0 { Label("Confirming saved observations…", systemImage: "arrow.triangle.2.circlepath").font(.footnote).foregroundStyle(AppTheme.secondary) }
        }
    }
}
