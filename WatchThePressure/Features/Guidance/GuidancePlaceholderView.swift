import SwiftUI

struct GuidancePlaceholderView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Image(systemName: "text.bubble").font(.largeTitle).foregroundStyle(AppTheme.accent).accessibilityHidden(true)
                Text("Understanding comes with context.").font(.largeTitle.weight(.semibold))
                Text("Available after validated risk analysis is configured.").font(.headline)
                Text("Health Guidance will help explain a validated assessment. There is no assessment to explain yet, and no AI recommendations are generated.")
                    .font(.body).foregroundStyle(AppTheme.secondary)
                Divider()
                SectionHeading(title: "A clear distinction")
                context("Measurements", "Values recorded with their source and signal-quality context.", "chart.xyaxis.line")
                context("Validated assessment", "Future research-backed analysis, separate from your measurements.", "doc.text.magnifyingglass")
                context("Guidance", "Future explanations of an assessment, clearly labeled as generated guidance.", "text.bubble")
                Text("This prototype does not provide a diagnosis or replace a healthcare professional.").font(.footnote).foregroundStyle(AppTheme.secondary)
            }.padding(24).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }.background(AppTheme.canvas).navigationTitle("Health Guidance").navigationBarTitleDisplayMode(.inline)
    }
    private func context(_ title: String, _ text: String, _ symbol: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol).foregroundStyle(AppTheme.secondary).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) { Text(title).font(.headline); Text(text).font(.subheadline).foregroundStyle(AppTheme.secondary) }
        }.accessibilityElement(children: .combine)
    }
}
