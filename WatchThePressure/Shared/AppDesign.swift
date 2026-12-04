import SwiftUI

/// Brand color is independent of operation errors and signal quality.
enum AppTheme {
    static let accent = Color("AccentColor")
    static let secondary = Color("SupportingText")
    static let action = Color("BrandAction")
    static let canvas = Color(uiColor: .systemBackground)
    static let inset = Color(uiColor: .secondarySystemBackground)
    static let pagePadding: CGFloat = 24
}

struct SectionHeading: View {
    let title: String
    var detail: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).font(.subheadline).foregroundStyle(AppTheme.secondary) }
        }
    }
}

struct BrandMark: View {
    var body: some View {
        Image("AppLogo")
            .resizable().scaledToFit().frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

struct AppErrorView: View {
    let title: String
    let message: String
    var retry: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: "exclamationmark.triangle")
                .font(.headline).symbolRenderingMode(.multicolor)
            Text(message).font(.subheadline).foregroundStyle(AppTheme.secondary)
            if let retry { Button("Try Again", action: retry).buttonStyle(.bordered).controlSize(.regular) }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.inset, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
    }
}

struct AppEmptyState: View {
    let title: String
    let symbol: String
    let message: String
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(AppTheme.secondary).accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold))
            Text(message).font(.subheadline).foregroundStyle(AppTheme.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 32)
        .accessibilityElement(children: .combine)
    }
}

struct MeasurementLoadingView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Latest measurement").font(.headline)
            HStack(spacing: 32) {
                VStack(alignment: .leading) { Text("Metric"); Text("— —").font(.largeTitle) }
                VStack(alignment: .leading) { Text("Metric"); Text("— —").font(.largeTitle) }
            }
            Text("Loading your saved observations")
        }
        .foregroundStyle(AppTheme.secondary).redacted(reason: .placeholder)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 20)
        .accessibilityElement(children: .ignore).accessibilityLabel("Loading measurements")
    }
}

/// Presentation-only names; unknown research keys remain visible without schema changes.
enum MetricPresentation {
    static func name(_ key: String) -> String {
        switch key {
        case "heartRate": "Heart rate"
        case "systolic": "Systolic"
        case "diastolic": "Diastolic"
        default: key.replacingOccurrences(of: "([a-z0-9])([A-Z])", with: "$1 $2", options: .regularExpression)
                .replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
    static func keys(_ metrics: [String: MetricValue]) -> [String] {
        let familiar = ["systolic", "diastolic", "heartRate"].filter { metrics[$0] != nil }
        return familiar + metrics.keys.filter { !familiar.contains($0) }.sorted()
    }
    static func value(_ metric: MetricValue) -> String {
        metric.value.isFinite ? metric.value.formatted(.number.precision(.fractionLength(0...1))) : "Unavailable"
    }
}

struct MetricValueView: View {
    let name: String
    let metric: MetricValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(MetricPresentation.name(name)).font(.subheadline).foregroundStyle(AppTheme.secondary)
            Text(MetricPresentation.value(metric))
                .font(.largeTitle.weight(.semibold)).monospacedDigit()
                .contentTransition(.numericText(value: metric.value.isFinite ? metric.value : 0))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: metric.value)
            Text(metric.value.isFinite ? metric.unit : "Value unavailable").font(.subheadline).foregroundStyle(AppTheme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(MetricPresentation.name(name)), \(MetricPresentation.value(metric)) \(metric.value.isFinite ? metric.unit : "")")
    }
}

struct SignalQualityView: View {
    let quality: SignalQuality?
    let simulated: Bool
    var body: some View {
        Label(label, systemImage: "waveform.badge.magnifyingglass")
            .font(.subheadline).foregroundStyle(AppTheme.secondary)
    }
    private var label: String {
        if simulated { return "Signal quality unknown · simulated source" }
        switch quality {
        case .acceptable: return "Reported signal quality: acceptable"
        case .poor: return "Reported signal quality: poor"
        default: return "Signal quality unknown"
        }
    }
}

struct SheetDoneButton: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View { Button("Done") { dismiss() }.fontWeight(.semibold) }
}
