import Charts
import SwiftUI

struct MetricSeries: Hashable, Identifiable {
    let name: String
    let unit: String
    var id: Self { self }
}
struct MetricChartPoint: Identifiable {
    let id: String
    let date: Date
    let value: Double
    let source: String
}

/// Select by both metric identifier and unit; never mix or invent unit conversions.
enum MetricChartData {
    static func series(in measurements: [Measurement]) -> [MetricSeries] {
        Set(measurements.flatMap { measurement in
            measurement.metrics.compactMap { key, metric in
                metric.value.isFinite ? MetricSeries(name: key, unit: metric.unit) : nil
            }
        }).sorted { ($0.name, $0.unit) < ($1.name, $1.unit) }
    }
    static func points(in measurements: [Measurement], series: MetricSeries) -> [MetricChartPoint] {
        measurements.compactMap { measurement in
            guard let metric = measurement.metrics[series.name], metric.unit == series.unit,
                  metric.value.isFinite else { return nil }
            return MetricChartPoint(id: measurement.id, date: measurement.timestamp,
                                    value: metric.value, source: measurement.source.rawValue)
        }.sorted { $0.date < $1.date }
    }
}

struct MetricChartView: View {
    let measurements: [Measurement]
    @State private var selected: MetricSeries?
    @State private var selectedDate: Date?
    @State private var showsValues = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var available: [MetricSeries] { MetricChartData.series(in: measurements) }
    private var points: [MetricChartPoint] {
        guard let selected else { return [] }
        return MetricChartData.points(in: measurements, series: selected)
    }
    private var selectedPoint: MetricChartPoint? {
        guard let selectedDate else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }
    private var axisDates: [Date] {
        guard let first = points.first?.date, let last = points.last?.date else { return [] }
        return first == last ? [first] : [first, last]
    }
    private var axisFormat: Date.FormatStyle {
        let span = (points.last?.date ?? .now).timeIntervalSince(points.first?.date ?? .now)
        if span < 300 { return .dateTime.hour().minute().second() }
        if span < 86_400 { return .dateTime.hour().minute() }
        return .dateTime.month(.abbreviated).day()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Metric and unit", selection: $selected) {
                ForEach(available) { series in
                    Text("\(MetricPresentation.name(series.name)) · \(series.unit)").tag(Optional(series))
                }
            }.pickerStyle(.menu).frame(minHeight: 44).accessibilityIdentifier("chart.metric")
            if let selected, let readout = selectedPoint ?? points.last {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(readout.value.formatted(.number.precision(.fractionLength(0...1)))) \(selected.unit)")
                        .font(.title2.weight(.semibold)).monospacedDigit().contentTransition(.numericText(value: readout.value))
                    Text(readout.date, format: .dateTime.month(.abbreviated).day().hour().minute().second())
                        .font(.footnote).foregroundStyle(AppTheme.secondary)
                    Text(readout.source == "simulated" ? "Simulated" : "Device-labeled · unverified").font(.footnote).foregroundStyle(AppTheme.secondary)
                }.accessibilityElement(children: .combine)
                Chart {
                    ForEach(points) { point in
                        LineMark(x: .value("Time", point.date), y: .value(selected.unit, point.value))
                            .foregroundStyle(by: .value("Source", point.source)).lineStyle(StrokeStyle(lineWidth: 2))
                        PointMark(x: .value("Time", point.date), y: .value(selected.unit, point.value))
                            .foregroundStyle(by: .value("Source", point.source)).symbolSize(28)
                            .accessibilityLabel("\(MetricPresentation.name(selected.name)), \(point.value.formatted()) \(selected.unit), \(point.date.formatted()), \(point.source)")
                    }
                    if let point = selectedPoint {
                        RuleMark(x: .value("Selected time", point.date)).foregroundStyle(Color.secondary.opacity(0.4))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        PointMark(x: .value("Selected time", point.date), y: .value(selected.unit, point.value))
                            .foregroundStyle(AppTheme.accent).symbolSize(70)
                    }
                }
                .chartForegroundStyleScale(domain: ["simulated", "device"], range: [AppTheme.accent, Color.secondary])
                .chartLegend(.hidden)
                .chartXSelection(value: $selectedDate)
                .chartXScale(range: .plotDimension(padding: 16))
                .chartXAxis {
                    AxisMarks(values: axisDates) { _ in
                        AxisValueLabel(format: axisFormat).foregroundStyle(AppTheme.secondary)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Color.secondary.opacity(0.15))
                        AxisValueLabel()
                    }
                }
                .frame(height: 220).padding(.top, 8)
                .accessibilityLabel("Recorded \(MetricPresentation.name(selected.name)) in \(selected.unit)")
                .accessibilityHint("Explore the chart values, or open all chart values below.")
                .accessibilityIdentifier("chart.plot")
                HStack {
                    Text("Touch and hold to explore").font(.footnote).foregroundStyle(AppTheme.secondary)
                    Spacer()
                    Button("All values") { showsValues = true }.font(.footnote).frame(minHeight: 44)
                }
                Text("Red: simulated. Gray: device-labeled, unverified. No medical thresholds are shown.")
                    .font(.footnote).foregroundStyle(AppTheme.secondary)
            } else {
                Text("No numeric chart data available.").foregroundStyle(AppTheme.secondary)
            }
        }
        .onChange(of: available, initial: true) { _, values in
            if selected == nil || !values.contains(where: { $0 == selected }) { selected = values.first }
        }
        .onChange(of: selected) { _, _ in selectedDate = nil }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: selectedPoint?.id)
        .sensoryFeedback(.selection, trigger: selectedPoint?.id) { _, new in new != nil }
        .sheet(isPresented: $showsValues) {
            NavigationStack {
                List(points.reversed()) { point in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(point.date, format: .dateTime.month(.abbreviated).day().hour().minute().second()).font(.subheadline)
                        Text("\(point.value.formatted()) \(selected?.unit ?? "")").font(.headline).monospacedDigit()
                        Text(point.source == "simulated" ? "Simulated" : "Device-labeled · unverified").font(.footnote).foregroundStyle(AppTheme.secondary)
                    }.accessibilityElement(children: .combine)
                }.navigationTitle(selected.map { MetricPresentation.name($0.name) } ?? "Chart values")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { SheetDoneButton() } }
            }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
    }
}
